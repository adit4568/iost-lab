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
	"encoding/binary"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/iost-official/go-iost/v3/account"
	"github.com/iost-official/go-iost/v3/common"
	msgpb "github.com/iost-official/go-iost/v3/consensus/synchro/pb"
	"github.com/iost-official/go-iost/v3/core/block"
	"github.com/iost-official/go-iost/v3/core/tx"
	"github.com/iost-official/go-iost/v3/crypto"
	"github.com/libp2p/go-libp2p/core/network"
	"google.golang.org/protobuf/proto"
)

func TestOrphanHuge(t *testing.T) {
	addr := os.Getenv("LIVE_ADDR")
	chainID, _ := strconv.Atoi(os.Getenv("LIVE_CHAIN"))
	n, _ := strconv.Atoi(os.Getenv("ORPHAN_N"))
	mode := os.Getenv("ORPHAN_MODE")
	sizeBytes, _ := strconv.Atoi(os.Getenv("ORPHAN_SIZE"))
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
	base := headNumFresh()
	if base == 0 {
		raw, _ := httpGet("http://127.0.0.1:30001/getChainInfo")
		t.Logf("raw getChainInfo=%.300s", raw)
		t.Fatalf("head parse failed")
	}
	num := base + 1
	if mode == "huge" {
		num = base + 900
	}
	t.Logf("witness=%s frames=%d head=%d number=%d mode=%s size=%d rss_start=%.1f MB", kp.ReadablePubkey(), n, base, num, mode, sizeBytes, nodeRSS())
	start := nodeRSS()
	beforeAlloc := heapAlloc()
	st, err := hh.NewStream(context.Background(), pid, "iostp2p/1.0")
	if err != nil {
		t.Fatalf("stream: %v", err)
	}
	defer st.Close()
	sent := 0
	sample := []string{}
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
		if sizeBytes > 0 {
			blk.Txs = []*tx.Tx{{Time: time.Now().UnixNano(), Expiration: time.Now().UnixNano() + 1000, ChainID: uint32(chainID),
				Actions: []*tx.Action{{Contract: "x", ActionName: "y", Data: strings.Repeat("A", sizeBytes)}}}}
			blk.Receipts = []*tx.TxReceipt{{Status: &tx.Status{Code: tx.Success}}}
		}
		blk.CalculateHeadHash()
		blk.Sign = kp.Sign(blk.HeadHash())
		if i == 0 || i == n-1 {
			sample = append(sample, common.Base58Encode(blk.HeadHash()))
		}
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
	midAlloc := heapAlloc()
	midHead := mustHead()
	t.Logf("after burst: sent=%d rss=%.1f MB delta=+%.1f MB (%.3f KB/frame) head=%d alloc_before=%d alloc_after=%d", sent, mid, mid-start, (mid-start)*1024/float64(max(sent, 1)), midHead, beforeAlloc, midAlloc)
	// wait for the node to cross several delSingle boundaries (every 10 linked blocks)
	time.Sleep(30 * time.Second)
	end := nodeRSS()
	endAlloc := heapAlloc()
	endHead := mustHead()
	t.Logf("after wait: rss=%.1f MB delta_vs_start=+%.1f MB delta_after_burst=+%.1f MB head=%d (blocks crossed=%d) alloc_after=%d", end, end-start, end-mid, endHead, endHead-midHead, endAlloc)
	if prof, err := httpGet("http://127.0.0.1:30003/debug/pprof/heap?debug=1"); err == nil {
		kept := 0
		for _, l := range strings.Split(prof, "\n") {
			if strings.Contains(l, "blockcache") {
				kept++
				if kept <= 8 {
					fmt.Printf("HEAP-right-now: %s\n", l)
				}
			}
		}
		fmt.Printf("HEAP blockcache lines now: %d\n", kept)
	}
	checkSyncBlock(t, st, uint32(chainID), sample)
}

func heapAlloc() int64 {
	resp, err := httpGet("http://127.0.0.1:30003/debug/pprof/heap?debug=1")
	if err != nil {
		return -1
	}
	for _, l := range strings.Split(resp, "\n") {
		if strings.HasPrefix(l, "# Alloc = ") {
			v, _ := strconv.ParseInt(strings.TrimSpace(strings.TrimPrefix(l, "# Alloc = ")), 10, 64)
			return v
		}
	}
	return -1
}

func mustHead() int64 {
	return headNumFresh()
}

// headNumFresh parses head_block whether the gateway emits a JSON string or a number.
func headNumFresh() int64 {
	raw, err := httpGet("http://127.0.0.1:30001/getChainInfo")
	if err != nil {
		return 0
	}
	var probe struct {
		HeadBlock json.RawMessage `json:"head_block"`
	}
	if err := json.Unmarshal([]byte(raw), &probe); err != nil {
		return 0
	}
	s := strings.Trim(string(probe.HeadBlock), `"`)
	v, _ := strconv.ParseInt(s, 10, 64)
	return v
}

func httpGet(url string) (string, error) {
	c := &http.Client{Timeout: 10 * time.Second}
	resp, err := c.Get(url)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	b, err := io.ReadAll(resp.Body)
	return string(b), err
}

// checkSyncBlock asks the node for an orphan block hash over the p2p SyncBlockRequest path.
// The node answers with SyncBlockResponse only when ChainBase.GetBlockByHash finds the hash in
// blockcache.hash2node (i.e. the orphan is still retained). No answer within 2 s = not retained.
func checkSyncBlock(t *testing.T, st network.Stream, chainID uint32, hashes []string) {
	for _, h := range hashes {
		info := &msgpb.BlockInfo{Hash: common.Base58Decode(h), Number: -1}
		b, _ := proto.Marshal(info)
		if _, err := st.Write(liveFrame(chainID, SyncBlockRequest, b, 0)); err != nil {
			t.Logf("RET %s write err=%v", h[:8], err)
			continue
		}
		deadline := time.Now().Add(6 * time.Second)
		got := false
		seen := map[string]int{}
		for time.Now().Before(deadline) {
			st.SetReadDeadline(deadline)
			hdr := make([]byte, dataBegin)
			if _, err := io.ReadFull(st, hdr); err != nil {
				break
			}
			ln := binary.BigEndian.Uint32(hdr[dataLengthBegin:dataLengthEnd])
			typ := MessageType(binary.BigEndian.Uint16(hdr[messageTypeBegin:messageTypeEnd]))
			payload := make([]byte, ln)
			if _, err := io.ReadFull(st, payload); err != nil {
				break
			}
			seen[typ.String()]++
			if typ == SyncBlockResponse {
				t.Logf("RET %s RETAINED: SyncBlockResponse len=%d", h[:8], ln)
				got = true
				break
			}
		}
		if !got {
			t.Logf("RET %s no SyncBlockResponse within 6s (seen=%v)", h[:8], seen)
		}
	}
}
