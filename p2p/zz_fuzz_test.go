package p2p

import "testing"

func FuzzParseP2PMessage(f *testing.F) {
	f.Add(make([]byte, 20))
	f.Add([]byte{0,0,4,0,0,9,0,1,0,0,0,0,0,0,0,0,0,0,0,0})
	f.Fuzz(func(t *testing.T, data []byte) {
		m, err := parseP2PMessage(data)
		if err == nil && m != nil {
			_ = m.messageType()
			_ = m.length()
			_ = m.checksum()
			_ = m.reserved()
			_ = m.isCompressed()
			_, _ = m.data()
			_ = m.needDedup()
		}
	})
}
