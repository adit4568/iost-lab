//go:build live

package p2p

// gRPC Subscribe with a large list of distinct event.Topic values: ec.subMap does
// LoadOrStore(topic, new(sync.Map)) for every topic in the request and never deletes the
// per-topic map on Unsubscribe. Measure node RSS growth and whether it persists after the
// stream is cancelled.
// Run: go test -tags live ./p2p -run TestSubscribeTopicLeak -v

import (
	"context"
	"testing"
	"time"

	rpcpb "github.com/iost-official/go-iost/v3/rpc/pb"
	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
)

func TestSubscribeTopicLeak(t *testing.T) {
	cc, err := grpc.Dial("127.0.0.1:30002", grpc.WithTransportCredentials(insecure.NewCredentials()))
	if err != nil {
		t.Fatalf("dial: %v", err)
	}
	defer cc.Close()
	cl := rpcpb.NewApiServiceClient(cc)

	const perCall = 100000
	rss0 := nodeRSS()
	t.Logf("start rss=%.1f MB", rss0)
	topicsFor := func(base int) []rpcpb.Event_Topic {
		topics := make([]rpcpb.Event_Topic, perCall)
		for i := range topics {
			topics[i] = rpcpb.Event_Topic(base + i)
		}
		return topics
	}
	call := func(tag string, topics []rpcpb.Event_Topic) {
		ctx, cancel := context.WithCancel(context.Background())
		st, err := cl.Subscribe(ctx, &rpcpb.SubscribeRequest{Topics: topics})
		if err != nil {
			cancel()
			t.Fatalf("%s subscribe: %v", tag, err)
		}
		_ = st
		time.Sleep(1500 * time.Millisecond)
		t.Logf("%s open rss=%.1f MB (delta %.1f)", tag, nodeRSS(), nodeRSS()-rss0)
		cancel()
		time.Sleep(1500 * time.Millisecond)
		t.Logf("%s cancelled rss=%.1f MB (delta %.1f)", tag, nodeRSS(), nodeRSS()-rss0)
	}
	call("rangeA-100k", topicsFor(1000))
	call("rangeA-again", topicsFor(1000))
	call("rangeB-100k", topicsFor(1000000))
	call("rangeC-100k", topicsFor(2000000))
	time.Sleep(3 * time.Second)
	t.Logf("final rss=%.1f MB (delta %.1f)", nodeRSS(), nodeRSS()-rss0)
	info, err := httpGet("http://127.0.0.1:30001/getChainInfo")
	if err != nil {
		t.Logf("node dead: %v", err)
	} else {
		t.Logf("node alive: %.100s", info)
	}
}
