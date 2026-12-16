package leveldb

import (
	"fmt"
	"testing"
)

func TestNegativeLimitReturnsAll(t *testing.T) {
	dir := t.TempDir()
	d, err := NewDB(dir)
	if err != nil {
		t.Fatal(err)
	}
	for i := 0; i < 250; i++ {
		if err := d.Put([]byte(fmt.Sprintf("b-x-%04d", i)), []byte("v")); err != nil {
			t.Fatal(err)
		}
	}
	all, err := d.KeysByRange([]byte("b-x-"), []byte("b-x."), -1)
	if err != nil {
		t.Fatal(err)
	}
	capd, _ := d.KeysByRange([]byte("b-x-"), []byte("b-x."), 100)
	t.Logf("limit=-1 -> %d keys; limit=100 -> %d keys", len(all), len(capd))
	if len(all) != 250 {
		t.Fatalf("expected 250 keys with limit=-1, got %d", len(all))
	}
}
