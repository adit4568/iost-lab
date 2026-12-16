package p2p

// Probe: does an unauthenticated peer grow the node peerstore without bound by
// sending RoutingTableResponse with many fake PeerInfo entries?
// Run: GOARCH=arm64 CGO_ENABLED=0 go test -count=1 ./p2p -run TestRoutingResponsePeerstoreGrowth -v

import (
	"context"
	"crypto/rand"
	"encoding/binary"
	"hash/crc32"
	"testing"
	"time"

	"github.com/iost-official/go-iost/v3/common"
	p2pb "github.com/iost-official/go-iost/v3/p2p/pb"
	libp2p "github.com/libp2p/go-libp2p"
	peerlib "github.com/libp2p/go-libp2p/core/peer"
	"github.com/libp2p/go-libp2p/p2p/muxer/yamux"
	"github.com/libp2p/go-libp2p/p2p/security/noise"
	"github.com/libp2p/go-libp2p/p2p/transport/tcp"
	"google.golang.org/protobuf/proto"
)

func fakePeerID() string {
	b := make([]byte, 34)
	b[0], b[1] = 0x12, 0x20
	_, _ = rand.Read(b[2:])
	return common.Base58Encode(b)
}

func buildRoutingFrame(t *testing.T, n int) []byte {
	t.Helper()
	resp := &p2pb.RoutingResponse{}
	for i := 0; i < n; i++ {
		resp.Peers = append(resp.Peers, &p2pb.PeerInfo{
			Id:    fakePeerID(),
			Addrs: []string{"/ip4/1.2.3.4/tcp/1234"},
		})
	}
	payload, err := proto.Marshal(resp)
	if err != nil {
		t.Fatal(err)
	}
	if len(payload) > maxDataLength {
		t.Fatalf("payload %d > maxDataLength", len(payload))
	}
	frame := make([]byte, dataBegin+len(payload))
	binary.BigEndian.PutUint32(frame, 1024)
	binary.BigEndian.PutUint16(frame[messageTypeBegin:messageTypeEnd], uint16(RoutingTableResponse))
	binary.BigEndian.PutUint16(frame[versionBegin:versionEnd], 1)
	binary.BigEndian.PutUint32(frame[dataLengthBegin:dataLengthEnd], uint32(len(payload)))
	binary.BigEndian.PutUint32(frame[dataChecksumBegin:dataChecksumEnd], crc32.ChecksumIEEE(payload))
	binary.BigEndian.PutUint32(frame[reservedBegin:reservedEnd], 0)
	copy(frame[dataBegin:], payload)
	return frame
}

func TestRoutingResponsePeerstoreGrowth(t *testing.T) {
	conf := &common.P2PConfig{
		ListenAddr:   "127.0.0.1:31238",
		ChainID:      1024,
		Version:      1,
		DataPath:     t.TempDir() + "/p2p",
		InboundConn:  20,
		OutboundConn: 10,
		AdminPort:    "31239",
	}
	ns, err := NewNetService(conf)
	if err != nil {
		t.Fatal(err)
	}
	if err := ns.Start(); err != nil {
		t.Fatal(err)
	}
	defer ns.Stop()

	pid, err := peerlib.Decode(ns.ID())
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	for round := 1; round <= 2; round++ {
		hh, err := libp2p.New(
			libp2p.Transport(tcp.NewTCPTransport),
			libp2p.Security(noise.ID, noise.New),
			libp2p.Muxer(yamux.ID, yamux.DefaultTransport),
			libp2p.ListenAddrStrings("/ip4/127.0.0.1/tcp/0"),
		)
		if err != nil {
			t.Fatal(err)
		}
		if err := hh.Connect(ctx, peerlib.AddrInfo{ID: pid, Addrs: ns.LocalAddrs()}); err != nil {
			t.Fatalf("round %d connect: %v", round, err)
		}
		st, err := hh.NewStream(ctx, pid, "iostp2p/1.0")
		if err != nil {
			t.Fatalf("round %d new stream: %v", round, err)
		}
		const npeers = 60000
		frame := buildRoutingFrame(t, npeers)
		r0 := rssMB()
		peers0 := len(ns.PeerManager.peerStore.Peers())
		if _, err := st.Write(frame); err != nil {
			t.Fatalf("round %d write: %v", round, err)
		}
		time.Sleep(5 * time.Second)
		r1 := rssMB()
		peers1 := len(ns.PeerManager.peerStore.Peers())
		t.Logf("round=%d peers_sent=%d frame=%d B, peerStore %d -> %d, RSS %.1f -> %.1f MB (+%.1f)",
			round, npeers, len(frame), peers0, peers1, r0, r1, r1-r0)
	}
}
