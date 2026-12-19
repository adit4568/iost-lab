package event

// Unit proof: Subscribe() stores one inner *sync.Map per distinct event.Topic value in
// Collector.subMap via LoadOrStore, and Unsubscribe() only deletes the subscription id from
// the inner map. The outer map entry is never removed -> unbounded growth driven by the
// attacker-chosen topic list.

import (
	"runtime"
	"testing"
	"time"
)

func TestSubMapLeak(t *testing.T) {
	ec := GetCollector()
	count := func() int {
		n := 0
		ec.subMap.Range(func(k, v any) bool { n++; return true })
		return n
	}
	before := count()
	const n = 100000
	topics := make([]Topic, n)
	for i := range topics {
		topics[i] = Topic(1000 + i)
	}
	id := time.Now().UnixNano()
	ch := ec.Subscribe(id, topics, nil)
	_ = ch
	afterSub := count() - before
	ec.Unsubscribe(id, topics)
	afterUnsub := count() - before
	var m runtime.MemStats
	runtime.ReadMemStats(&m)
	t.Logf("subMap keys: before=%d afterSubscribe=+%d afterUnsubscribe=+%d HeapAlloc=%d MB", before, afterSub, afterUnsub, m.HeapAlloc>>20)
	if afterUnsub < n {
		t.Fatalf("expected %d leaked outer entries, got %d", n, afterUnsub)
	}
	// second Subscribe on the same topics must not grow the outer map again
	ch2 := ec.Subscribe(time.Now().UnixNano(), topics, nil)
	_ = ch2
	t.Logf("after re-subscribe same topics: +%d", count()-before)
}
