package vm

import (
	"testing"

	"github.com/iost-official/go-iost/v3/core/contract"
)

var kinds = []string{"string", "bool", "number", "json"}

func FuzzUnmarshalArgs(f *testing.F) {
	f.Add("[]", 0, 0)
	f.Add(`["a","b",1,true,{"x":1}]`, 5, 0)
	f.Fuzz(func(t *testing.T, data string, n int, seed int) {
		abi := &contract.ABI{Name: "f"}
		for i := 0; i < n%8; i++ {
			k := (seed + i) % 4
			if k < 0 {
				k = -k
			}
			abi.Args = append(abi.Args, kinds[k])
		}
		_, _ = UnmarshalArgs(abi, data)
	})
}
