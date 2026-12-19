package wal

import (
	"bytes"
	"testing"
)

// zz: WAL record decoder fuzz (local disk data plane; checks torn/garbage frames don't panic).
func FuzzWALDecode(f *testing.F) {
	f.Add([]byte{})
	f.Add(bytes.Repeat([]byte{0}, 32))
	f.Add([]byte{8, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3, 4})
	f.Fuzz(func(t *testing.T, data []byte) {
		d := newDecoder(bytes.NewReader(data))
		log := &Log{}
		for i := 0; i < 64; i++ {
			if err := d.decode(log); err != nil {
				return
			}
			if log.Type == LogType_entryType {
				_ = mustUnmarshalEntry(log.Data)
			}
			if log.Type == LogType_crcType {
				_ = log.Check(d.crc.Sum64())
			}
		}
	})
}
