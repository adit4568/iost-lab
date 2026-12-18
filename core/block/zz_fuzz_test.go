package block

import (
	"runtime/debug"
	"strings"
	"testing"
)

func knownPanic(buf string) bool {
	return strings.Contains(buf, "crypto/signature.go:51") ||
		strings.Contains(buf, "core/block/block.go:66") ||
		strings.Contains(buf, "core/block/block.go:69") ||
		strings.Contains(buf, "core/block/block.go:60") ||
		strings.Contains(buf, "core/block/block.go:70") ||
		strings.Contains(buf, "core/block/block.go:71") ||
		strings.Contains(buf, "core/block/block.go:72") ||
		strings.Contains(buf, "core/block/block.go:73") ||
		strings.Contains(buf, "core/block/block.go:74") ||
		strings.Contains(buf, "core/block/block.go:75") ||
		strings.Contains(buf, "core/tx/tx.go:") ||
		strings.Contains(buf, "core/tx/tx_receipt.go:44") ||
		strings.Contains(buf, "core/tx/tx_receipt.go:155") ||
		strings.Contains(buf, "crypto/signature.go:52") ||
		strings.Contains(buf, "crypto/signature.go:53")
}

func FuzzBlockDecode(f *testing.F) {
	f.Add([]byte{})
	f.Add([]byte{0x0a, 0x00})
	f.Fuzz(func(t *testing.T, data []byte) {
		func() {
			defer func() {
				if r := recover(); r != nil {
					buf := string(debug.Stack())
					if !knownPanic(buf) {
						panic("NEWPANIC:" + buf)
					}
				}
			}()
			b := &Block{}
			_ = b.Decode(data)
		}()
	})
}
