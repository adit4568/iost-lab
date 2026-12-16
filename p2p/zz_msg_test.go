package p2p

import "testing"

// A peer can send a SyncBlockResponse/NewBlock frame whose payload is a protobuf
// message with missing Head/Sign. This test shows the p2p layer accepts it and
// hands the raw bytes to subscribers unmodified.
func TestEmptyBlockFrameAccepted(t *testing.T) {
	const mainnetChainID = 1024
	msg := newP2PMessage(mainnetChainID, SyncBlockResponse, 1, defaultReservedFlag, []byte{})
	if msg.length() != 0 {
		t.Fatalf("unexpected length %d", msg.length())
	}
	parsed, err := parseP2PMessage(msg.content())
	if err != nil {
		t.Fatalf("p2p layer rejected frame: %v", err)
	}
	data, err := parsed.data()
	if err != nil {
		t.Fatalf("data(): %v", err)
	}
	t.Logf("type=%v data_len=%d", parsed.messageType(), len(data))
	if len(data) != 0 {
		t.Fatalf("want empty payload")
	}
}
