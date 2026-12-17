//go:build live

package p2p

// Orphan/new-block retention probe: a peer sends NewBlock frames whose head is self-signed and whose
// parent hash does not exist. VerifySelf passes (signature by the declared witness, len(Txs)==len(Receipts)),
// then blockcache keeps the node. Measure what the node retains.
// Run: LIVE_ADDR=/ip4/127.0.0.1/tcp/30000/p2p/<id> LIVE_MODE=orphan LIVE_CHAIN=1020 ORPHAN_N=2000 \
//      go test -tags live ./p2p -run TestOrphanRetention -v

import (
	"crypto/rand"
	"encoding/json"
	"io"
	"net/http"
	"os"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/iost-official/go-iost/v3/account"
	"github.com/iost-official/go-iost/v3/core/block"
	"github.com/iost-official/go-iost/v3/crypto"
)

func httpPost(url, body string) (string, error) {
	c := &http.Client{Timeout: 5 * time.Second}
	resp, err := c.Post(url, "application/x-www-form-urlencoded", strings.NewReader(body))
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	b, err := io.ReadAll(resp.Body)
	return string(b), err
}

func headNumber() (int64, error) {
	s, err := httpPost("http://127.0.0.1:30001/getChainInfo", "{}")
	if err != nil {
		return 0, err
	}
	var m map[string]any
	if err := json.Unmarshal([]byte(s), &m); err != nil {
		return 0, err
	}
	switch v := m["head_block"].(type) {
	case string:
		return strconv.ParseInt(v, 10, 64)
	case float64:
		return int64(v), nil
	}
	return 0, nil
}

func TestOrphanRetention(t *testing.T) {
	addr := os.Getenv("LIVE_ADDR")
	chainID, _ := strconv.Atoi(os.Getenv("LIVE_CHAIN"))
	n, _ := strconv.Atoi(os.Getenv("ORPHAN_N"))
	if addr == "" {
		t.Skip("LIVE_ADDR not set")
	}
	if n == 0 {
		n = 2000
	}
	hh, pid := liveDial(t, addr)
	defer hh.Close()
	kp, err := account.NewKeyPair(nil, crypto.Ed25519)
	if err != nil {
		t.Fatal(err)
	}
	base, err := headNumber()
	if err != nil {
		t.Fatalf("head: %v", err)
	}
	t.Logf("attacker witness=%s frames=%d head=%d", kp.ReadablePubkey(), n, base)
	start := nodeRSS()
	t.Logf("rss start=%.1f MB", start)
	sent := 0
	for i := 0; i < n; i++ {
		parent := make([]byte, 32)
		rand.Read(parent)
		parent[0], parent[1], parent[2], parent[3] = byte(i>>24), byte(i>>16), byte(i>>8), byte(i)
		head := &block.BlockHead{
			Version:    0,
			ParentHash: parent,
			Number:     base + 1,
			Witness:    kp.ReadablePubkey(),
			Time:       time.Now().UnixNano(),
		}
		blk := &block.Block{Head: head}
		blk.Sign = kp.Sign(blk.HeadHash())
		payload, err := blk.Encode()
		if err != nil {
			t.Fatalf("encode: %v", err)
		}
		if err := sendOnce(t, hh, pid, liveFrame(uint32(chainID), NewBlock, payload, 0)); err != nil {
			time.Sleep(30 * time.Millisecond)
			continue
		}
		sent++
		if i%500 == 0 && i > 0 {
			r := nodeRSS()
			t.Logf("sent=%d rss=%.1f MB (+%.1f)", sent, r, r-start)
			time.Sleep(200 * time.Millisecond)
		}
	}
	time.Sleep(3 * time.Second)
	end := nodeRSS()
	d := (end - start) * 1024 / float64(sent)
	t.Logf("sent=%d rss end=%.1f MB delta=+%.1f MB (%.2f KB per accepted frame)", sent, end, end-start, d)
	if bc, err := httpPost("http://127.0.0.1:30003/debug/blockcache/", "{}"); err == nil {
		t.Logf("blockcache draw bytes=%d", len(bc))
	}
}
