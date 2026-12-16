package block

import (
	"testing"

	blockpb "github.com/iost-official/go-iost/v3/core/block/pb"
	"google.golang.org/protobuf/proto"
)

// Simulate a P2P NewBlock/SyncBlockResponse message with a valid protobuf but no Head field.
func TestDecodeEmptyBlock(t *testing.T) {
	raw, _ := proto.Marshal(&blockpb.Block{})
	t.Logf("wire bytes=%d (%x)", len(raw), raw)
	b := &Block{}
	err := b.Decode(raw)
	t.Logf("Decode returned err=%v", err)
}
