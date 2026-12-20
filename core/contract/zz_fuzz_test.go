package contract

import (
	"testing"
)

// zz: ABI JSON parser fuzz (Compile/Compiler.Parse path used by iwallet deploy + genesis).
func FuzzContractParse(f *testing.F) {
	f.Add(`{"abi":[{"name":"a","args":["string"],"returns":[]}]}`)
	f.Add(`null`)
	f.Add(`{"abi":[{"name":"a","args":["string"],"returns":[]}]} trailing`)
	f.Fuzz(func(t *testing.T, abi string) {
		c := &Compiler{}
		ct, err := c.Parse("t.iost", "module.exports=class{}", abi)
		if err == nil && ct != nil && ct.Info != nil {
			for _, a := range ct.Info.Abi {
				_ = a.Name
			}
		}
		var d Contract
		_ = d.Decode(abi)
		_ = d.B64Decode(abi)
		_ = d.VerifySelf()
	})
}
