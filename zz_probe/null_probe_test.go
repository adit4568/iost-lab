package zz_probe

import (
	"testing"

	rpcpb "github.com/iost-official/go-iost/v3/rpc/pb"
	"google.golang.org/protobuf/encoding/protojson"
)

func TestNullInRepeatedMessage(t *testing.T) {
	cases := []string{
		`{"amountLimit":[null]}`,
		`{"amountLimit":[{"token":"*","val":"unlimited"},null]}`,
		`{"actions":[null]}`,
		`{"actions":[{"contract":"token.iost","actionName":"transfer","data":"[]"},null]}`,
	}
	for _, c := range cases {
		var tr rpcpb.Transaction
		err := protojson.Unmarshal([]byte(c), &tr)
		t.Logf("in=%s err=%v amountLimit=%v actions=%v", c, err, tr.AmountLimit, tr.Actions)
	}
}
