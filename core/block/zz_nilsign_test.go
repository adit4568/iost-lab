package block

import (
	"testing"

	blockpb "github.com/iost-official/go-iost/v3/core/block/pb"
)

// zz: FromPb with Head set but Sign pointer nil -> does it panic (same root cause class as F1 nil Head)?
func TestZZFromPbNilSign(t *testing.T) {
	br := &blockpb.Block{
		Head: &blockpb.BlockHead{Number: 1},
		// Sign deliberately nil
	}
	defer func() {
		if r := recover(); r != nil {
			t.Logf("PANIC reproduced: %v", r)
		}
	}()
	b := &Block{}
	b.FromPb(br)
	t.Logf("no panic, sign=%v", b.Sign)
}
