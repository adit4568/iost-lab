#!/usr/bin/env bash
# Drive the live node with the three frames and record what the node does.
set -u
export CGO_ENABLED=1
export CGO_CFLAGS="-I$PWD/vm/v8vm/v8/include/_linux_amd64"
export CGO_LDFLAGS="-L$PWD/vm/v8vm/v8/libv8/_linux_amd64"
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"

alive() { kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo dead; }
pidrss() { awk '/VmRSS/{print $2/1024" MB"}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null || echo "-"; }

echo "== sanity: gateway answers =="
NID=$(curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin)['network']['id'])" 2>/dev/null)
echo "node peer id: $NID"
ADDR="/ip4/127.0.0.1/tcp/30000/p2p/$NID"
echo "node state: $(alive)  rss: $(pidrss)"

echo
echo "== probe 1: RoutingTableResponse with 60000 fake peers (F3 class) =="
LIVE_ADDR="$ADDR" LIVE_MODE=route LIVE_NPEERS=60000 LIVE_CHAIN=1020 \
  go test -tags live -count=1 ./p2p -run TestLiveNode -v 2>&1 | tee /tmp/live1.raw | grep -aE 'sent RoutingTableResponse|node_rss after|PASS|FAIL|panic|error|\.go:[0-9]+:' || true
echo "node state: $(alive)  rss: $(pidrss)"

echo
echo "== probe 2: compressed PublishTx, 213 MB declared (F2 class) =="
LIVE_ADDR="$ADDR" LIVE_MODE=snappy LIVE_CHAIN=1020 \
  go test -tags live -count=1 ./p2p -run TestLiveNode -v 2>&1 | tee /tmp/live2.raw | grep -aE 'sent compressed|node_rss after|PASS|FAIL|panic|error|\.go:[0-9]+:' || true
echo "node state: $(alive)  rss: $(pidrss)"

echo
echo "== probe 3: SyncBlockResponse with Head but no Sign (F1 class) =="
LIVE_ADDR="$ADDR" LIVE_MODE=nilhead LIVE_CHAIN=1020 \
  go test -tags live -count=1 ./p2p -run TestLiveNode -v 2>&1 | tee /tmp/live3.raw | grep -aE 'sent SyncBlockResponse|node_rss after|PASS|FAIL|panic|error|\.go:[0-9]+:' || true
sleep 3
echo "node state after nilhead frame: $(alive)"
echo "--- last node log lines ---"; tail -12 node.log 2>/dev/null || true

echo
echo "== restart node, probe 4: SyncBlockResponse with empty payload =="
kill "$(cat /tmp/node.pid)" 2>/dev/null || true
sleep 4
(./bin/iserver -f /tmp/iserver.yml >> node.log 2>&1 & echo $! > /tmp/node.pid)
sleep 25
echo "node state: $(alive)"
LIVE_ADDR=/ip4/127.0.0.1/tcp/30000 LIVE_MODE=emptyblock LIVE_CHAIN=1020 \
  go test -tags live -count=1 ./p2p -run TestLiveNode -v 2>&1 | tee /tmp/live3.raw | grep -aE 'sent SyncBlockResponse|node_rss after|PASS|FAIL|panic|error|\.go:[0-9]+:' || true
sleep 3
echo "node state after empty block frame: $(alive)"
echo "--- last node log lines ---"; tail -15 node.log 2>/dev/null || true

echo
echo "== restart node, probe 5: NewBlock gossip with empty payload =="
kill "$(cat /tmp/node.pid)" 2>/dev/null || true
sleep 4
(./bin/iserver -f /tmp/iserver.yml >> node.log 2>&1 & echo $! > /tmp/node.pid)
sleep 25
NID=$(curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin)['network']['id'])" 2>/dev/null)
ADDR="/ip4/127.0.0.1/tcp/30000/p2p/$NID"
echo "node state: $(alive) peer id: $NID"
LIVE_ADDR="$ADDR" LIVE_MODE=newblock LIVE_CHAIN=1020 \
  go test -tags live -count=1 ./p2p -run TestLiveNode -v 2>&1 | tee /tmp/live5.raw | grep -aE 'sent NewBlock|node_rss after|PASS|FAIL|panic' || true
sleep 3
echo "node state after NewBlock gossip frame: $(alive)"
grep -aE "^panic|SIGSEGV" node.log | tail -4 || true
