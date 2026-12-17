//go:build live

package p2p

// Minimal trigger for the nil Status dereference in TxReceipt.FromPb: one NewBlock frame whose
// block carries a receipt without a Status field (proto omits the optional message).
// Run: LIVE_ADDR=... LIVE_CHAIN=1020 go test -tags live ./p2p -run TestReceiptStatusCrash -v

import (
	"context"
	"crypto/rand"
	"os"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/iost-official/go-iost/v3/account"
	"github.com/iost-official/go-iost/v3/core/block"
	"github.com/iost-official/go-iost/v3/core/tx"
	"github.com/iost-official/go-iost/v3/crypto"
)

func TestReceiptStatusCrash(t *testing.T) {
	addr := os.Getenv("LIVE_ADDR")
	chainID, _ := strconv.Atoi(os.Getenv("LIVE_CHAIN"))
	if addr == "" {
		t.Skip("LIVE_ADDR not set")
	}
	hh, pid := liveDial(t, addr)
	defer hh.Close()
	kp, err := account.NewKeyPair(nil, crypto.Ed25519)
	if err != nil {
		t.Fatal(err)
	}
	base := headNumFresh()
	if base == 0 {
		t.Fatalf("head parse failed")
	}
	parent := make([]byte, 32)
	rand.Read(parent)
	head := &block.BlockHead{
		Version:    0,
		ParentHash: parent,
		Number:     base + 1,
		Witness:    kp.ReadablePubkey(),
		Time:       time.Now().UnixNano(),
	}
	blk := &block.Block{
		Head:     head,
		Receipts: []*tx.TxReceipt{{}},
	}
	blk.CalculateHeadHash()
	blk.Sign = kp.Sign(blk.HeadHash())
	payload, err := blk.Encode()
	if err != nil {
		t.Fatalf("encode: %v", err)
	}
	t.Logf("head=%d payload=%d bytes witness=%s", base, len(payload), kp.ReadablePubkey())
	st, err := hh.NewStream(context.Background(), pid, "iostp2p/1.0")
	if err != nil {
		t.Fatalf("stream: %v", err)
	}
	if _, err := st.Write(liveFrame(uint32(chainID), NewBlock, payload, 0)); err != nil {
		t.Logf("write failed: %v", err)
	}
	time.Sleep(4 * time.Second)
	info, err := httpGet("http://127.0.0.1:30001/getChainInfo")
	if err != nil {
		t.Logf("NODE DEAD (getChainInfo: %v)", err)
	} else if strings.Contains(info, "code") && strings.Contains(info, "message") {
		t.Logf("NODE DEAD (gateway: %.120s)", info)
	} else {
		t.Logf("NODE ALIVE: %.120s", info)
	}
}
