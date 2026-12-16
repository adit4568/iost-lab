#!/usr/bin/env bash
# Orphan-block retention: self-signed NewBlock frames with nonexistent parent. Does the node keep them?
set -u
export CGO_ENABLED=1
export CGO_CFLAGS="-I$PWD/vm/v8vm/v8/include/_linux_amd64"
export CGO_LDFLAGS="-L$PWD/vm/v8vm/v8/libv8/_linux_amd64"
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2/1024" MB"}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null || echo dead; }
draw() { curl -s -m 10 http://127.0.0.1:30003/debug/blockcache/ | wc -c; }
nid() { curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin)['network']['id'])" 2>/dev/null; }

sep "node"
if ! curl -s -m 3 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block; then
  (./bin/iserver -f /tmp/iserver.yml >> orphan.log 2>&1 & echo $! > /tmp/node.pid)
  for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
fi
ADDR="/ip4/127.0.0.1/tcp/30000/p2p/$(nid)"
echo "addr=$ADDR rss=$(rss) blockcache_draw_bytes=$(draw)"

sep "streaming variant: one stream, 3000 frames"
A=$(draw); R0=$(rss)
LIVE_ADDR="$ADDR" LIVE_CHAIN=1020 ORPHAN_N=3000 \
  go test -tags live -count=1 ./p2p -run TestOrphanStream -v 2>&1 | tee /tmp/orphan_stream.raw | grep -aE 'witness=|sent=|rss_end|heap top|blockcache|PASS|FAIL|panic' || true
sleep 3
echo "  before: rss=$R0 draw_bytes=$A"
echo "  after : rss=$(rss) draw_bytes=$(draw)"

for N in 2000 8000; do
  sep "send $N orphan blocks (self-signed, random parent)"
  A=$(draw); R0=$(rss)
  LIVE_ADDR="$ADDR" LIVE_MODE=orphan LIVE_CHAIN=1020 ORPHAN_N=$N \
    go test -tags live -count=1 ./p2p -run TestOrphanRetention -v 2>&1 | tee /tmp/orphan_$N.raw | grep -aE 'rss start|sent=|rss end|blockcache draw|attacker witness|PASS|FAIL|panic' || true
  sleep 3
  echo "  before: rss=$R0 draw_bytes=$A"
  echo "  after : rss=$(rss) draw_bytes=$(draw)"
done

sep "node verdict"
curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | head -c 200; echo
echo "alive: $(kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo yes || echo no)"
echo "error lines:"; grep -aiE "single|verify block basics|out of limit" orphan.log | tail -6
