//go:build live

package p2p

// Orphan retention, streaming variant: one long-lived stream, many self-signed NewBlock frames with
// nonexistent parents. Measures RSS and heap attribution on the node.
// Run: LIVE_ADDR=... LIVE_CHAIN=1020 ORPHAN_N=3000 LIVE_MODE=orphan2 go test -tags live ./p2p -run TestOrphanStream -v

import (
	"context"
	"crypto/rand"
	"fmt"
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

func heapTop() string {
	resp, err := http.Get("http://127.0.0.1:30003/debug/pprof/heap?debug=1")
	if err != nil {
		return err.Error()
	}
	defer resp.Body.Close()
	b, _ := io.ReadAll(resp.Body)
	lines := strings.Split(string(b), "\n")
	out := []string{}
	for i, l := range lines {
		if i < 12 {
			out = append(out, l)
		}
		if strings.Contains(l, "blockcache") && len(out) < 30 {
			out = append(out, l)
		}
	}
	return strings.Join(out, "\n")
}

func TestOrphanStream(t *testing.T) {
	addr := os.Getenv("LIVE_ADDR")
	chainID, _ := strconv.Atoi(os.Getenv("LIVE_CHAIN"))
	n, _ := strconv.Atoi(os.Getenv("ORPHAN_N"))
	if addr == "" {
		t.Skip("LIVE_ADDR not set")
	}
	if n == 0 {
		n = 3000
	}
	hh, pid := liveDial(t, addr)
	defer hh.Close()
	kp, err := account.NewKeyPair(nil, crypto.Ed25519)
	if err != nil {
		t.Fatal(err)
	}
	base, _ := headNumber()
	st, err := hh.NewStream(context.Background(), pid, "iostp2p/1.0")
	if err != nil {
		t.Fatalf("stream: %v", err)
	}
	defer st.Close()
	t.Logf("witness=%s frames=%d head=%d rss_start=%.1f MB", kp.ReadablePubkey(), n, base, nodeRSS())
	start := nodeRSS()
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
		if _, err := st.Write(liveFrame(uint32(chainID), NewBlock, payload, 0)); err != nil {
			t.Logf("write failed at %d: %v", i, err)
			break
		}
		sent++
		if i%1000 == 0 && i > 0 {
			fmt.Printf("sent=%d rss=%.1f MB\n", sent, nodeRSS())
			time.Sleep(500 * time.Millisecond)
		}
	}
	time.Sleep(5 * time.Second)
	end := nodeRSS()
	t.Logf("sent=%d rss_end=%.1f MB delta=+%.1f MB (%.3f KB per frame)", sent, end, end-start, (end-start)*1024/float64(max(sent, 1)))
	t.Logf("heap top after:\n%s", heapTop())
}
