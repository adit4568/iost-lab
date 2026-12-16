//go:build live

package p2p

// Live-node probes. These dial a running node (the one started in CI from config/iserver.yml)
// and send frames over an unauthenticated iostp2p/1.0 stream.
// Run: LIVE_ADDR=/ip4/127.0.0.1/tcp/30000/p2p/<id> LIVE_MODE=route go test -tags live ./p2p -run TestLiveNode -v

import (
	"context"
	"encoding/binary"
	"hash/crc32"
	"os"
	"strconv"
	"strings"
	"testing"
	"time"

	p2pb "github.com/iost-official/go-iost/v3/p2p/pb"
	libp2p "github.com/libp2p/go-libp2p"
	hostlib "github.com/libp2p/go-libp2p/core/host"
	peerlib "github.com/libp2p/go-libp2p/core/peer"
	"github.com/libp2p/go-libp2p/p2p/muxer/yamux"
	"github.com/libp2p/go-libp2p/p2p/security/noise"
	"github.com/libp2p/go-libp2p/p2p/transport/tcp"
	"google.golang.org/protobuf/proto"
)

func liveFrame(chainID uint32, mtype MessageType, payload []byte, reserved uint32) []byte {
	frame := make([]byte, dataBegin+len(payload))
	binary.BigEndian.PutUint32(frame, chainID)
	binary.BigEndian.PutUint16(frame[messageTypeBegin:messageTypeEnd], uint16(mtype))
	binary.BigEndian.PutUint16(frame[versionBegin:versionEnd], 1)
	binary.BigEndian.PutUint32(frame[dataLengthBegin:dataLengthEnd], uint32(len(payload)))
	binary.BigEndian.PutUint32(frame[dataChecksumBegin:dataChecksumEnd], crc32.ChecksumIEEE(payload))
	binary.BigEndian.PutUint32(frame[reservedBegin:reservedEnd], reserved)
	copy(frame[dataBegin:], payload)
	return frame
}

func nodeRSS() float64 {
	out, err := os.ReadFile("/tmp/node.pid")
	if err != nil {
		return 0
	}
	pid := strings.TrimSpace(string(out))
	st, err := os.ReadFile("/proc/" + pid + "/status")
	if err != nil {
		return 0
	}
	for _, l := range strings.Split(string(st), "\n") {
		if strings.HasPrefix(l, "VmRSS:") {
			f := strings.Fields(l)
			kb, _ := strconv.Atoi(f[1])
			return float64(kb) / 1024.0
		}
	}
	return 0
}

func liveDial(t *testing.T, addr string) (hostlib.Host, peerlib.ID) {
	t.Helper()
	ai, err := peerlib.AddrInfoFromString(addr)
	if err != nil {
		t.Fatalf("addr: %v", err)
	}
	hh, err := libp2p.New(
		libp2p.Transport(tcp.NewTCPTransport),
		libp2p.Security(noise.ID, noise.New),
		libp2p.Muxer(yamux.ID, yamux.DefaultTransport),
		libp2p.ListenAddrStrings("/ip4/127.0.0.1/tcp/0"),
	)
	if err != nil {
		t.Fatalf("host: %v", err)
	}
	if err := hh.Connect(context.Background(), *ai); err != nil {
		t.Fatalf("connect: %v", err)
	}
	return hh, ai.ID
}

func sendOnce(t *testing.T, hh hostlib.Host, pid peerlib.ID, frame []byte) error {
	st, err := hh.NewStream(context.Background(), pid, "iostp2p/1.0")
	if err != nil {
		return err
	}
	_, err = st.Write(frame)
	return err
}

func routePayload(t *testing.T, n int) []byte {
	resp := &p2pb.RoutingResponse{}
	for i := 0; i < n; i++ {
		resp.Peers = append(resp.Peers, &p2pb.PeerInfo{
			Id:    fakePeerID(),
			Addrs: []string{"/ip4/1.2.3.4/tcp/1234"},
		})
	}
	b, err := proto.Marshal(resp)
	if err != nil {
		t.Fatal(err)
	}
	return b
}

func snappyPayload() []byte {
	payload := []byte{0x00, 'A'}
	payload = append(payload, 0x81, 0xda, 0x8c, 0x01) // varint 213120001
	for i := 0; i < 100; i++ {
		payload = append(payload, 0xfe, 0x01, 0x00)
	}
	return payload
}

func TestLiveNode(t *testing.T) {
	addr := os.Getenv("LIVE_ADDR")
	mode := os.Getenv("LIVE_MODE")
	chainID, _ := strconv.Atoi(os.Getenv("LIVE_CHAIN"))
	if addr == "" || mode == "" {
		t.Skip("LIVE_ADDR/LIVE_MODE not set")
	}
	hh, pid := liveDial(t, addr)
	defer hh.Close()

	rss0 := nodeRSS()
	switch mode {
	case "route":
		n, _ := strconv.Atoi(os.Getenv("LIVE_NPEERS"))
		if n == 0 {
			n = 60000
		}
		frame := liveFrame(uint32(chainID), RoutingTableResponse, routePayload(t, n), 0)
		err := sendOnce(t, hh, pid, frame)
		t.Logf("sent RoutingTableResponse peers=%d frame=%d B write_err=%v node_rss=%.1f MB", n, len(frame), err, rss0)
	case "route_loop":
		n, _ := strconv.Atoi(os.Getenv("LIVE_NPEERS"))
		iters, _ := strconv.Atoi(os.Getenv("LIVE_ITERS"))
		if n == 0 {
			n = 60000
		}
		if iters == 0 {
			iters = 5
		}
		frame := liveFrame(uint32(chainID), RoutingTableResponse, routePayload(t, n), 0)
		for i := 1; i <= iters; i++ {
			err := sendOnce(t, hh, pid, frame)
			time.Sleep(2 * time.Second)
			t.Logf("iter=%d peers_per_frame=%d frame=%d B write_err=%v node_rss=%.1f MB (delta %.1f)",
				i, n, len(frame), err, nodeRSS(), nodeRSS()-rss0)
		}
	case "snappy":
		frame := liveFrame(uint32(chainID), PublishTx, snappyPayload(), 1)
		err := sendOnce(t, hh, pid, frame)
		t.Logf("sent compressed PublishTx frame=%d B write_err=%v node_rss=%.1f MB", len(frame), err, rss0)
	case "snappy_loop":
		iters, _ := strconv.Atoi(os.Getenv("LIVE_ITERS"))
		if iters == 0 {
			iters = 10
		}
		frame := liveFrame(uint32(chainID), PublishTx, snappyPayload(), 1)
		for i := 1; i <= iters; i++ {
			err := sendOnce(t, hh, pid, frame)
			time.Sleep(2 * time.Second)
			t.Logf("iter=%d frame=%d B write_err=%v node_rss=%.1f MB (delta %.1f)",
				i, len(frame), err, nodeRSS(), nodeRSS()-rss0)
		}

	case "fuzz":
		skip := map[int]bool{}
		for _, s := range strings.Split(os.Getenv("LIVE_SKIP"), ",") {
			if v, err := strconv.Atoi(strings.TrimSpace(s)); err == nil {
				skip[v] = true
			}
		}
		all := []MessageType{NewBlock, NewBlockHash, NewBlockRequest, SyncBlockHashRequest, SyncBlockHashResponse, SyncBlockRequest, SyncHeight, PublishTx}
		types := all[:0:0]
		for _, mt := range all {
			if !skip[int(mt)] {
				types = append(types, mt)
			}
		}
		payloads := [][]byte{
			nil,
			{0x00},
			{0x0a, 0x00},
			{0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x01},
			[]byte("not a protobuf at all, just text"),
			func() []byte { b := make([]byte, 4096); for i := range b { b[i] = byte(i * 7) }; return b }(),
			func() []byte { b := make([]byte, 1024*1024); for i := range b { b[i] = 0xff }; return b }(),
		}
		for _, mt := range types {
			for pi, pl := range payloads {
				if len(pl) > maxDataLength {
					continue
				}
				frame := liveFrame(uint32(chainID), mt, pl, 0)
				err := sendOnce(t, hh, pid, frame)
				time.Sleep(400 * time.Millisecond)
				st := nodeRSS()
				alive := st > 0
				t.Logf("type=%d(%s) payload=%d write_err=%v node_alive=%v rss=%.1f MB", int(mt), mt, len(pl), err, alive, st)
				if !alive {
					t.Fatalf("node died on type=%d payload_index=%d len=%d", int(mt), pi, len(pl))
				}
			}
		}
	case "emptyblock":
		frame := liveFrame(uint32(chainID), SyncBlockResponse, nil, 0)
		err := sendOnce(t, hh, pid, frame)
		t.Logf("sent SyncBlockResponse payload=0 frame=%d B write_err=%v node_rss=%.1f MB", len(frame), err, rss0)
	case "newblock":
		frame := liveFrame(uint32(chainID), NewBlock, nil, 0)
		err := sendOnce(t, hh, pid, frame)
		t.Logf("sent NewBlock (gossip) payload=0 frame=%d B write_err=%v node_rss=%.1f MB", len(frame), err, rss0)
	case "nilhead":
		payload := []byte{0x0a, 0x00}
		frame := liveFrame(uint32(chainID), SyncBlockResponse, payload, 0)
		err := sendOnce(t, hh, pid, frame)
		t.Logf("sent SyncBlockResponse head-without-sign frame=%d B write_err=%v node_rss=%.1f MB", len(frame), err, rss0)
	default:
		t.Fatalf("unknown mode %s", mode)
	}

	time.Sleep(6 * time.Second)
	rss1 := nodeRSS()
	t.Logf("node_rss after: %.1f MB (delta %.1f)", rss1, rss1-rss0)
}
