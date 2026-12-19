package merkletree

import (
	"bytes"
	"testing"
)

// zz: MerkleTree Build/MerklePath adversarial inputs (empty, dup leaves, random hash lookup).
func FuzzMerkleBuild(f *testing.F) {
	f.Add([]byte{1, 2, 3})
	f.Add([]byte{})
	f.Fuzz(func(t *testing.T, data []byte) {
		if len(data) > 4096 {
			data = data[:4096]
		}
		// split into chunks of up to 32 bytes as leaves
		var leaves [][]byte
		for i := 0; i < len(data); i += 32 {
			e := i + 32
			if e > len(data) {
				e = len(data)
			}
			leaves = append(leaves, bytes.Clone(data[i:e]))
		}
		m := &MerkleTree{}
		m.Build(leaves)
		_ = m.RootHash()
		for _, l := range leaves {
			_, _ = m.MerklePath(l)
		}
		_, _ = m.MerklePath(data)
	})
}
