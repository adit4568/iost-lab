//go:build live

package p2p

// PublishTx path: can a peer push malformed/unsigned transactions into a node and hurt it?
// Run: LIVE_ADDR=... LIVE_CHAIN=1020 go test -tags live ./p2p -run TestTxMatrix -v

import (
	"io"
	"math/rand"
	"net/http"
	"strings"
	"os"
	"strconv"
	"testing"
	"time"

	txpb "github.com/iost-official/go-iost/v3/core/tx/pb"
	"google.golang.org/protobuf/proto"
)

func txCase(name string, payload []byte, t *testing.T) []byte {
	t.Logf("case=%s bytes=%d", name, len(payload))
	return payload
}

func TestTxMatrix(t *testing.T) {
	addr := os.Getenv("LIVE_ADDR")
	gw := os.Getenv("RPC_GW")
	chainID, _ := strconv.Atoi(os.Getenv("LIVE_CHAIN"))
	if gw == "" {
		gw = "http://127.0.0.1:30001"
	}
	if addr == "" {
		t.Skip("LIVE_ADDR not set")
	}
	rawInfo := func() string {
		resp, err := (&http.Client{Timeout: 5 * time.Second}).Post(gw+"/getChainInfo", "application/json", strings.NewReader("{}"))
		if err != nil {
			return err.Error()
		}
		defer resp.Body.Close()
		b, _ := io.ReadAll(resp.Body)
		return string(b)
	}
	t.Logf("raw chain info: %s", rawInfo())
	before, err := chainState(gw)
	if err != nil {
		t.Fatalf("chain info: %v", err)
	}
	t.Logf("before head=%d", before.Head)

	rnd := make([]byte, 64)
	rand.Read(rnd)
	big := make([]byte, 600*1024)

	// valid protobuf, plausible tx, but zero signatures and zero signers
	unsigned, _ := proto.Marshal(&txpb.Tx{
		Time:       time.Now().UnixNano(),
		Expiration: time.Now().UnixNano() + int64(time.Hour),
		GasLimit:   100000,
		GasRatio:   1,
		ChainId:    uint32(chainID),
		Publisher:  "admin",
	})
	// tx with one action that has an empty contract name
	emptyAction, _ := proto.Marshal(&txpb.Tx{
		Time:       time.Now().UnixNano(),
		Expiration: time.Now().UnixNano() + int64(time.Hour),
		GasLimit:   100000,
		GasRatio:   1,
		ChainId:    uint32(chainID),
		Publisher:  "admin",
		Actions:    []*txpb.Action{{}},
	})
	cases := map[string][]byte{
		"empty":        {},
		"random64":     rnd,
		"unsigned":     unsigned,
		"empty_action": emptyAction,
		"big600k":      big,
	}

	hh, pid := liveDial(t, addr)
	defer hh.Close()
	for name, payload := range cases {
		frame := liveFrame(uint32(chainID), PublishTx, payload, 0)
		err := sendOnce(t, hh, pid, frame)
		ci, cerr := chainState(gw)
		t.Logf("case=%s bytes=%d senderr=%v head=%d chainerr=%v", name, len(payload), err, ci.Head, cerr)
		time.Sleep(1200 * time.Millisecond)
	}
	time.Sleep(5 * time.Second)

	after, err := chainState(gw)
	if err != nil {
		t.Fatalf("chain info after: %v (node may be down)", err)
	}
	t.Logf("after head=%d lib=%d advanced=%v", after.Head, after.Lib, after.Head > before.Head)
}
