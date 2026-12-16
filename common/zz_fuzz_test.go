package common

import "testing"

func FuzzDecimalFromString(f *testing.F) {
	f.Add("1.0", 8)
	f.Add("-1", -1)
	f.Add("0.0000000001", 18)
	f.Fuzz(func(t *testing.T, s string, scale int) {
		d, err := NewDecimalFromString(s, scale)
		if err == nil && d != nil {
			_ = d.Float64()
			_ = d.String()
			_ = d.ShrinkScale()
			_ = d.Neg()
		}
	})
}
