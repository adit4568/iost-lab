// dynamicpb fuzz across every protobuf message registered by go-iost
// (rpc, contract, blockcache, merkle, synchro, crypto, wal, tx, block, p2p).
// Each message is decoded with proto.Unmarshal and with protojson.Unmarshal so
// that malformed wire input cannot panic the decoders themselves.
package zz_pbdyn

import (
	"testing"

	"google.golang.org/protobuf/encoding/protojson"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/reflect/protoreflect"
	"google.golang.org/protobuf/reflect/protoregistry"
	"google.golang.org/protobuf/types/dynamicpb"

	_ "github.com/iost-official/go-iost/v3/consensus/synchro/pb"
	_ "github.com/iost-official/go-iost/v3/core/block/pb"
	_ "github.com/iost-official/go-iost/v3/core/blockcache"
	_ "github.com/iost-official/go-iost/v3/core/contract"
	_ "github.com/iost-official/go-iost/v3/core/merkletree"
	_ "github.com/iost-official/go-iost/v3/core/tx/pb"
	_ "github.com/iost-official/go-iost/v3/crypto/pb"
	_ "github.com/iost-official/go-iost/v3/db/wal"
	_ "github.com/iost-official/go-iost/v3/p2p/pb"
	_ "github.com/iost-official/go-iost/v3/rpc/pb"
)

func msgTypes() []protoreflect.MessageDescriptor {
	var out []protoreflect.MessageDescriptor
	protoregistry.GlobalFiles.RangeFiles(func(fd protoreflect.FileDescriptor) bool {
		for i := 0; i < fd.Messages().Len(); i++ {
			out = append(out, fd.Messages().Get(i))
		}
		return true
	})
	return out
}

func FuzzProtoIostMessages(f *testing.F) {
	f.Add([]byte{})
	descs := msgTypes()
	if len(descs) == 0 {
		f.Fatal("no message descriptors registered")
	}
	f.Logf("messages: %d", len(descs))
	f.Fuzz(func(t *testing.T, data []byte) {
		for _, md := range descs {
			m := dynamicpb.NewMessage(md)
			_ = proto.Unmarshal(data, m)
			m2 := dynamicpb.NewMessage(md)
			_ = protojson.Unmarshal(data, m2)
			_ = protojson.Unmarshal([]byte(`{"`+string(data)+`":null}`), m2)
		}
	})
}
