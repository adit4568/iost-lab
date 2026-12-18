#!/usr/bin/env bash
# Sybil height sync: 5 peers claim SyncHeight far above head -> IsCatchingUp stall?
set -u
export CGO_ENABLED=1
export CGO_CFLAGS="-I$PWD/vm/v8vm/v8/include/_linux_amd64"
export CGO_LDFLAGS="-L$PWD/vm/v8vm/v8/libv8/_linux_amd64"
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2/1024" MB"}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null || echo dead; }
headn() { curl -s -m 5 http://127.0.0.1:30001/getChainInfo | python3 -c "import sys,json;print(json.load(sys.stdin).get('head_block'))" 2>/dev/null; }
nid() { curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin)['network']['id'])" 2>/dev/null; }

sep "node"
if ! curl -s -m 3 http://127.0.0.1:30001/getChainInfo | grep -q head_block; then
  (./bin/iserver -f /tmp/iserver.yml >> node.log 2>&1 & echo $! > /tmp/node.pid)
  for _ in $(seq 1 60); do curl -s -m 2 http://127.0.0.1:30001/getChainInfo | grep -q head_block && break; sleep 2; done
fi
ADDR="/ip4/127.0.0.1/tcp/30000/p2p/$(nid)"
echo "addr=$ADDR rss=$(rss) head=$(headn)"
LIVE_ADDR="$ADDR" LIVE_CHAIN=1020 go test -tags live -count=1 ./p2p -run TestSybilHeightStall -v 2>&1 | tee sybil.raw | grep -aE 'baseline|sybil|refreshed|expiry|\.go|PASS|FAIL|panic' | cut -c1-260
sep "post"
echo "rss=$(rss) head=$(headn) alive=$(kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo yes || echo no)"
sep "node.log panic"
grep -a -A 22 '^panic' node.log | head -40
