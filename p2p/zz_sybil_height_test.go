//go:build live

package p2p

// 5 unauthenticated peers claim a SyncHeight far above the local head.
// heightSync takes the median of >=5 neighbours and IsCatchingUp() = head+120 < median
// gates block generation (pob.doGenerateBlock) and block broadcast (pob.doVerifyBlock).
// This test measures whether block production stops while the entries are fresh and
// resumes after the 60 s expiry.
// Run: LIVE_ADDR=/ip4/... LIVE_CHAIN=1020 go test -tags live ./p2p -run TestSybilHeightStall -v

import (
	"context"
	"os"
	"strconv"
	"testing"
	"time"

	msgpb "github.com/iost-official/go-iost/v3/consensus/synchro/pb"
	hostlib "github.com/libp2p/go-libp2p/core/host"
	peerlib "github.com/libp2p/go-libp2p/core/peer"
	"google.golang.org/protobuf/proto"
)

func TestSybilHeightStall(t *testing.T) {
	addr := os.Getenv("LIVE_ADDR")
	chainID, _ := strconv.Atoi(os.Getenv("LIVE_CHAIN"))
	if addr == "" {
		t.Skip("LIVE_ADDR not set")
	}
	h0 := headNumFresh()
	time.Sleep(5 * time.Second)
	h1 := headNumFresh()
	t.Logf("baseline head %d -> %d in 5s (%.2f blk/s)", h0, h1, float64(h1-h0)/5)

	const n = 5
	hosts := make([]hostlib.Host, 0, n)
	pids := make([]peerlib.ID, 0, n)
	for i := 0; i < n; i++ {
		hh, pid := liveDial(t, addr)
		hosts = append(hosts, hh)
		pids = append(pids, pid)
	}
	defer func() {
		for _, hh := range hosts {
			hh.Close()
		}
	}()
	send := func(i int, height int64) {
		sh := &msgpb.SyncHeight{Height: height, Time: time.Now().Unix()}
		payload, err := proto.Marshal(sh)
		if err != nil {
			t.Fatalf("marshal: %v", err)
		}
		st, err := hosts[i].NewStream(context.Background(), pids[i], "iostp2p/1.0")
		if err != nil {
			t.Fatalf("stream %d: %v", i, err)
		}
		defer st.Close()
		if _, err := st.Write(liveFrame(uint32(chainID), SyncHeight, payload, 0)); err != nil {
			t.Logf("write %d: %v", i, err)
		}
	}
	for i := 0; i < n; i++ {
		send(i, h1+5000)
	}
	time.Sleep(3 * time.Second)
	a := headNumFresh()
	time.Sleep(10 * time.Second)
	b := headNumFresh()
	t.Logf("sybil 5 peers, height=%d: head %d -> %d in 10s (%.2f blk/s)", h1+5000, a, b, float64(b-a)/10)

	for i := 0; i < n; i++ {
		send(i, b+5000)
	}
	c := headNumFresh()
	time.Sleep(10 * time.Second)
	d := headNumFresh()
	t.Logf("refreshed sybil heights: head %d -> %d in 10s (%.2f blk/s)", c, d, float64(d-c)/10)

	t.Logf("stop sending, wait 70s for height entry expiry (60s)")
	time.Sleep(70 * time.Second)
	e := headNumFresh()
	time.Sleep(10 * time.Second)
	f := headNumFresh()
	t.Logf("after expiry: head %d -> %d in 10s (%.2f blk/s)", e, f, float64(f-e)/10)
}
