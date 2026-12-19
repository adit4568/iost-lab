package crypto

import (
	"testing"
)

func FuzzSignatureVerify(f *testing.F) {
	f.Add(uint8(1), []byte("hello"), []byte("pub"), []byte("sig"))
	f.Add(uint8(2), []byte("msg"), make([]byte, 32), make([]byte, 64))
	f.Add(uint8(0), []byte(""), []byte(""), []byte(""))
	f.Add(uint8(255), []byte("x"), []byte("0"), []byte("1"))
	f.Fuzz(func(t *testing.T, algo uint8, msg, pub, sig []byte) {
		s := &Signature{Algorithm: Algorithm(algo), Sig: sig, Pubkey: pub}
		_ = s.Verify(msg)
		// encode/decode round trip of attacker-shaped data
		if b, err := s.Encode(); err == nil {
			s2 := &Signature{}
			if err := s2.Decode(b); err == nil {
				_ = s2.Verify(msg)
			}
		}
		// raw decode of arbitrary bytes
		s3 := &Signature{}
		if err := s3.Decode(sig); err == nil {
			_ = s3.Verify(msg)
		}
		_ = s.Hash()
		_ = s.ToBytes()
	})
}
