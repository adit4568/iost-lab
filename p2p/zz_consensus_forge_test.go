//go:build live

package p2p

// Consensus boundary: can a non-witness peer get the node to link a block it signed itself?
// Run: LIVE_ADDR=/ip4/127.0.0.1/tcp/30000/p2p/<id> LIVE_CHAIN=1020 LIVE_MODE=forge go test -tags live ./p2p -run TestForgeBlock -v

import (
	"encoding/json"
	"io"
	"net/http"
	"os"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/iost-official/go-iost/v3/account"
	"github.com/iost-official/go-iost/v3/common"
	"github.com/iost-official/go-iost/v3/core/block"
	"github.com/iost-official/go-iost/v3/crypto"
)

type chainInfo struct {
	Head     int64  `json:"head_block"`
	HeadHash string `json:"head_block_hash"`
	Lib      int64  `json:"lib_block"`
}

func chainState(gw string) (chainInfo, error) {
	var ci chainInfo
	c := &http.Client{Timeout: 5 * time.Second}
	resp, err := c.Post(gw+"/getChainInfo", "application/json", strings.NewReader("{}"))
	if err != nil {
		return ci, err
	}
	defer resp.Body.Close()
	b, _ := io.ReadAll(resp.Body)
	var raw map[string]any
	if err := json.Unmarshal(b, &raw); err != nil {
		return ci, err
	}
	switch v := raw["head_block"].(type) {
	case string:
		ci.Head, _ = strconv.ParseInt(v, 10, 64)
	case float64:
		ci.Head = int64(v)
	}
	switch v := raw["lib_block"].(type) {
	case string:
		ci.Lib, _ = strconv.ParseInt(v, 10, 64)
	case float64:
		ci.Lib = int64(v)
	}
	ci.HeadHash, _ = raw["head_block_hash"].(string)
	return ci, nil
}

func TestForgeBlock(t *testing.T) {
	addr := os.Getenv("LIVE_ADDR")
	gw := os.Getenv("RPC_GW")
	chainID, _ := strconv.Atoi(os.Getenv("LIVE_CHAIN"))
	if gw == "" {
		gw = "http://127.0.0.1:30001"
	}
	if addr == "" {
		t.Skip("LIVE_ADDR not set")
	}
	before, err := chainState(gw)
	if err != nil {
		t.Fatalf("chain info: %v", err)
	}
	if v := os.Getenv("LIVE_HEAD"); v != "" {
		before.Head, _ = strconv.ParseInt(v, 10, 64)
	}
	if v := os.Getenv("LIVE_HEADHASH"); v != "" {
		before.HeadHash = v
	}
	if before.Head == 0 || before.HeadHash == "" {
		t.Fatalf("no head to extend (head=%d hash=%q)", before.Head, before.HeadHash)
	}
	t.Logf("before head=%d lib=%d hash=%s", before.Head, before.Lib, before.HeadHash)

	kp, err := account.NewKeyPair(nil, crypto.Ed25519)
	if err != nil {
		t.Fatal(err)
	}
	parent := common.Base58Decode(before.HeadHash)
	head := &block.BlockHead{
		Version:    0,
		ParentHash: parent,
		Number:     before.Head + 1,
		Witness:    kp.ReadablePubkey(),
		Time:       time.Now().UnixNano(),
	}
	blk := &block.Block{Head: head}
	blk.Sign = kp.Sign(blk.HeadHash())
	payload, err := blk.Encode()
	if err != nil {
		t.Fatalf("encode: %v", err)
	}
	t.Logf("forged block num=%d witness=%s parent=%s bytes=%d", head.Number, head.Witness, before.HeadHash, len(payload))

	hh, pid := liveDial(t, addr)
	defer hh.Close()
	mtype := NewBlock
	if os.Getenv("LIVE_MTYPE") == "resp" {
		mtype = SyncBlockResponse
	}
	for i := 0; i < 5; i++ {
		if err := sendOnce(t, hh, pid, liveFrame(uint32(chainID), mtype, payload, 0)); err != nil {
			t.Logf("send %d err: %v", i, err)
		} else {
			t.Logf("sent frame %d type=%s bytes=%d", i, mtype.String(), len(payload))
		}
		time.Sleep(400 * time.Millisecond)
	}
	time.Sleep(4 * time.Second)

	after, err := chainState(gw)
	if err != nil {
		t.Fatalf("chain info after: %v", err)
	}
	accepted := after.Head > before.Head && after.HeadHash != before.HeadHash
	t.Logf("after head=%d lib=%d hash=%s accepted_forged=%v", after.Head, after.Lib, after.HeadHash, accepted)
	if accepted {
		t.Logf("HEAD CHANGED after forged block - investigate")
	}
}
