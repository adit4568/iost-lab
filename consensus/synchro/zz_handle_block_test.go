package synchro

import (
	"testing"

	"github.com/iost-official/go-iost/v3/p2p"
)

func TestHandleBlockMalformedPanics(t *testing.T) {
	b := &blockSync{}
	msg := p2p.NewIncomingMessage(p2p.PeerID("peer"), []byte{}, p2p.NewBlock)
	defer func() {
		if r := recover(); r != nil {
			t.Logf("PANIC reproduced from handleBlock: %v", r)
			return
		}
		t.Fatal("no panic")
	}()
	b.handleBlock(msg)
}
