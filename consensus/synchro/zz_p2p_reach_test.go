package synchro

import (
	"context"
	"encoding/binary"
	"hash/crc32"
	"testing"
	"time"

	"github.com/iost-official/go-iost/v3/common"
	"github.com/iost-official/go-iost/v3/p2p"

	libp2p "github.com/libp2p/go-libp2p"
	peerlib "github.com/libp2p/go-libp2p/core/peer"
	"github.com/libp2p/go-libp2p/p2p/muxer/yamux"
	"github.com/libp2p/go-libp2p/p2p/security/noise"
	"github.com/libp2p/go-libp2p/p2p/transport/tcp"
)

// End-to-end style repro: a libp2p peer connects to the node's p2p listener,
// opens an "iostp2p/1.0" stream and sends a SyncBlockResponse frame with an
// empty payload. Expected result: the node process dies from the nil-pointer
// panic in block.(*Block).FromPb called from blockSync.handleBlock.
func TestP2PNilHeadBlockCrash(t *testing.T) {
	dir := t.TempDir()
	conf := &common.P2PConfig{
		ListenAddr:   "127.0.0.1:31234",
		ChainID:      1024, // mainnet
		Version:      1,
		DataPath:     dir + "/p2p",
		InboundConn:  20,
		OutboundConn: 10,
		AdminPort:    "31235",
	}
	ns, err := p2p.NewNetService(conf)
	if err != nil {
		t.Fatal(err)
	}
	if err := ns.Start(); err != nil {
		t.Fatal(err)
	}
	newBlockSync(ns) // node-side handler for NewBlock / SyncBlockResponse

	h, err := libp2p.New(
		libp2p.Transport(tcp.NewTCPTransport),
		libp2p.Security(noise.ID, noise.New),
		libp2p.Muxer(yamux.ID, yamux.DefaultTransport),
		libp2p.ListenAddrStrings("/ip4/127.0.0.1/tcp/0"),
	)
	if err != nil {
		t.Fatal(err)
	}
	pid, err := peerlib.Decode(ns.ID())
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	if err := h.Connect(ctx, peerlib.AddrInfo{ID: pid, Addrs: ns.LocalAddrs()}); err != nil {
		t.Fatalf("connect: %v", err)
	}
	s, err := h.NewStream(ctx, pid, "iostp2p/1.0")
	if err != nil {
		t.Fatalf("new stream: %v", err)
	}

	// Frame: chainID(4) type(2) version(2) length(4) crc(4) reserved(4) data
	data := []byte{}
	frame := make([]byte, 20+len(data))
	binary.BigEndian.PutUint32(frame[0:4], 1024)
	binary.BigEndian.PutUint16(frame[4:6], uint16(p2p.SyncBlockResponse))
	binary.BigEndian.PutUint16(frame[6:8], 1)
	binary.BigEndian.PutUint32(frame[8:12], uint32(len(data)))
	binary.BigEndian.PutUint32(frame[12:16], crc32.ChecksumIEEE(data))
	binary.BigEndian.PutUint32(frame[16:20], 0)
	if _, err := s.Write(frame); err != nil {
		t.Fatalf("write frame: %v", err)
	}
	t.Logf("sent %d-byte frame (SyncBlockResponse, empty payload) to node %s", len(frame), ns.ID())
	time.Sleep(3 * time.Second)
	t.Log("survived (panic not triggered)")
}
