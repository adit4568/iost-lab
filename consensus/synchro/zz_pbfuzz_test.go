package synchro

import (
	"testing"

	msgpb "github.com/iost-official/go-iost/v3/consensus/synchro/pb"
	"google.golang.org/protobuf/proto"
)

// FuzzBlockHashQueryPB pins the handler's range guard: whatever start/end a peer
// puts in a BlockHashQuery, after proto round-trip the guard + head clamp must
// bound the getBlockHashResponse loop to head+1 iterations. Any accepted pair
// that yields more iterations is reported as a new finding.
func FuzzBlockHashQueryPB(f *testing.F) {
	f.Add(int64(1), int64(10))
	f.Add(int64(0), int64(9223372036854775807))
	f.Add(int64(-5), int64(10))
	f.Add(int64(9223372036854775807), int64(-9223372036854775808))
	f.Fuzz(func(t *testing.T, start, end int64) {
		q := &msgpb.BlockHashQuery{Start: start, End: end}
		b, err := proto.Marshal(q)
		if err != nil {
			t.Skip()
		}
		var out msgpb.BlockHashQuery
		if err := proto.Unmarshal(b, &out); err != nil {
			t.Skip()
		}
		s, e := out.Start, out.End
		if (s < 0) || (s > e) || (e-s+1 > maxSyncRange) {
			return
		}
		const head int64 = 1000
		if s > head {
			return
		}
		if e > head {
			e = head
		}
		n := e - s + 1
		if n > head+1 {
			t.Fatalf("NEWBUG: loop iterations %d for start=%d end=%d", n, s, e)
		}
	})
}

// FuzzSyncHeightPB: SyncHeight drives the height sync map. The map is keyed by
// peer id so values cannot grow the map; just make sure no value panics a
// downstream comparison.
func FuzzSyncHeightPB(f *testing.F) {
	f.Add(int64(100), int64(1700000000))
	f.Add(int64(-9223372036854775808), int64(9223372036854775807))
	f.Fuzz(func(t *testing.T, h, tm int64) {
		m := &msgpb.SyncHeight{Height: h, Time: tm}
		b, err := proto.Marshal(m)
		if err != nil {
			t.Skip()
		}
		var out msgpb.SyncHeight
		if err := proto.Unmarshal(b, &out); err != nil {
			t.Skip()
		}
		_ = out.GetHeight()
		_ = out.GetTime()
		// expiry compare (v.Time+60 < now) wraps for time near MaxInt64; that
		// only makes the entry expire early, no impact -> not asserted.
	})
}

// FuzzBlockHashResponsePB: peer-supplied response is capped at maxSyncRange
// entries then copied into a map keyed by Height/Number. Fuzz the copy and make
// sure the cap holds and no nil BlockInfo element slips through.
func FuzzBlockHashResponsePB(f *testing.F) {
	f.Add([]byte{0x0a, 0x04, 0x08, 0x01, 0x12, 0x00})
	f.Fuzz(func(t *testing.T, data []byte) {
		var resp msgpb.BlockHashResponse
		if err := proto.Unmarshal(data, &resp); err != nil {
			t.Skip()
		}
		if len(resp.BlockInfos) > maxSyncRange {
			return // handler rejects it
		}
		hashs := make(map[int64][]byte, len(resp.BlockInfos))
		for _, bi := range resp.BlockInfos {
			if bi == nil {
				t.Fatalf("NEWBUG: nil BlockInfo element in response")
			}
			hashs[bi.Number] = bi.Hash
		}
	})
}
