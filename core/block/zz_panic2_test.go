package block

import (
	"testing"

	blockpb "github.com/iost-official/go-iost/v3/core/block/pb"
	"google.golang.org/protobuf/proto"
)

func TestDecodeNoSign(t *testing.T) {
	raw, _ := proto.Marshal(&blockpb.Block{Head: &blockpb.BlockHead{Version: 1, Number: 123, Witness: "x", Time: 1}})
	b := &Block{}
	err := b.Decode(raw)
	t.Logf("Decode err=%v", err)
}
