package db

import (
	"testing"

	"github.com/iost-official/go-iost/v3/db/mvcc"
)

func TestZZMVCCDupKeys(t *testing.T) {
	d, err := NewCacheMVCCDB(t.TempDir(), mvcc.MapCache)
	if err != nil {
		t.Fatal(err)
	}
	if err := d.Put("StateTable", "k1", "v1"); err != nil {
		t.Fatal(err)
	}
	t.Logf("after put1 keys=%v", mustKeys(t, d))
	d.Commit("tag1")
	if err := d.Put("StateTable", "k1", "v2"); err != nil {
		t.Fatal(err)
	}
	t.Logf("after put2 keys=%v", mustKeys(t, d))
	if err := d.Put("StateTable", "k2", "v3"); err != nil {
		t.Fatal(err)
	}
	t.Logf("after put3 keys=%v", mustKeys(t, d))
	// same key written after a fork chain (two commits)
	d.Commit("tag2")
	if err := d.Put("StateTable", "k2", "v4"); err != nil {
		t.Fatal(err)
	}
	if err := d.Put("StateTable", "k3", "v5"); err != nil {
		t.Fatal(err)
	}
	t.Logf("after commit2+puts keys=%v", mustKeys(t, d))
}

func mustKeys(t *testing.T, d *CacheMVCCDB) []string {
	k, err := d.KeysByRange("StateTable", "", "zzzz", 100)
	if err != nil {
		t.Fatal(err)
	}
	return k
}
