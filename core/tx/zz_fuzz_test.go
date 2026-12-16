package tx

import (
	"runtime/debug"
	"strings"
	"testing"
)

func FuzzTxDecode(f *testing.F) {
	f.Add([]byte{})
	f.Add([]byte{0x0a, 0x00})
	f.Fuzz(func(t *testing.T, data []byte) {
		defer func() {
			if r := recover(); r != nil {
				buf := string(debug.Stack())
				if !strings.Contains(buf, "signature.go:51") && !strings.Contains(buf, "crypto/signature.go:52") {
					panic("NEWPANIC:" + buf)
				}
			}
		}()
		tr := &Tx{}
		if err := tr.Decode(data); err == nil {
			_ = tr.VerifySelf()
			_ = tr.Hash()
			_ = tr.CheckSize()
			CheckBadTx(tr)
		}
	})
}
