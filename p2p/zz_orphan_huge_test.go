//go:build live

package p2p

// Orphan retention, huge-Number variant: the same self-signed NewBlock frames with a mainnet-sized
// Number (base + 1_000_000) so that blockcache.delSingle()'s `Number <= linkedHeight` prune never
// applies. Measures RSS right after the burst and again after the node has crossed several
// DelSingleBlockTime (10-block) boundaries.
// Run: LIVE_ADDR=... LIVE_CHAIN=1020 ORPHAN_N=3000 ORPHAN_MODE=huge \
//      go test -tags live ./p2p -run TestOrphanHuge -v

import (
	"context"
	"crypto/rand"
	"fmt"
	"os"
	"strconv"
	"testing"
	"time"

	"github.com/iost-official/go-iost/v3/account"
	"github.com/iost-official/go-iost/v3/core/block"
	"github.com/iost-official/go-iost/v3/crypto"
)

func TestOrphanHuge(t *testing.T) {
	addr := os.Getenv("LIVE_ADDR")
	chainID, _ := strconv.Atoi(os.Getenv("LIVE_CHAIN"))
	n, _ := strconv.Atoi(os.Getenv("ORPHAN_N"))
	mode := os.Getenv("ORPHAN_MODE")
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
	base, err := headNumber()
	if err != nil {
		t.Fatalf("head: %v", err)
	}
	num := base + 1
	if mode == "huge" {
		num = base + 1_000_000
	}
	t.Logf("witness=%s frames=%d head=%d number=%d mode=%s rss_start=%.1f MB", kp.ReadablePubkey(), n, base, num, mode, nodeRSS())
	start := nodeRSS()
	st, err := hh.NewStream(context.Background(), pid, "iostp2p/1.0")
	if err != nil {
		t.Fatalf("stream: %v", err)
	}
	defer st.Close()
	sent := 0
	for i := 0; i < n; i++ {
		parent := make([]byte, 32)
		rand.Read(parent)
		parent[0], parent[1], parent[2], parent[3] = byte(i>>24), byte(i>>16), byte(i>>8), byte(i)
		head := &block.BlockHead{
			Version:    0,
			ParentHash: parent,
			Number:     num,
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
			fmt.Printf("sent=%d rss=%.1f MB head=%d\n", sent, nodeRSS(), mustHead())
			time.Sleep(300 * time.Millisecond)
		}
	}
	time.Sleep(4 * time.Second)
	mid := nodeRSS()
	midHead := mustHead()
	t.Logf("after burst: sent=%d rss=%.1f MB delta=+%.1f MB (%.3f KB/frame) head=%d", sent, mid, mid-start, (mid-start)*1024/float64(max(sent, 1)), midHead)
	// wait for the node to cross several delSingle boundaries (every 10 linked blocks)
	time.Sleep(25 * time.Second)
	end := nodeRSS()
	endHead := mustHead()
	t.Logf("after wait: rss=%.1f MB delta_vs_start=+%.1f MB delta_after_burst=+%.1f MB head=%d (blocks crossed=%d)", end, end-start, end-mid, endHead, endHead-midHead)
}

func mustHead() int64 {
	n, _ := headNumber()
	return n
}
