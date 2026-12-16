#!/usr/bin/env bash
# Malformed-payload sweep across every remotely registered p2p message type.
set -u
export CGO_ENABLED=1
export CGO_CFLAGS="-I$PWD/vm/v8vm/v8/include/_linux_amd64"
export CGO_LDFLAGS="-L$PWD/vm/v8vm/v8/libv8/_linux_amd64"
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"

alive() { kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo dead; }
rss() { awk '/VmRSS/{printf "%.1f", $2/1024}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null || echo 0; }

NID=$(curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin)['network']['id'])" 2>/dev/null)
ADDR="/ip4/127.0.0.1/tcp/30000/p2p/$NID"
echo "peer id: $NID  state=$(alive) rss=$(rss) MB"
echo
echo "== malformed payloads against NewBlock, NewBlockHash, NewBlockRequest, SyncBlockHashRequest/Response, SyncBlockRequest, SyncHeight, PublishTx =="
LIVE_ADDR="$ADDR" LIVE_MODE=fuzz LIVE_CHAIN=1020 LIVE_SKIP="${LIVE_SKIP:-3,9}" \
  go test -tags live -count=1 ./p2p -run TestLiveNode -v 2>&1 | grep -aE "type=|node died|PASS|FAIL|panic|node_rss after" || true
echo "final: state=$(alive) rss=$(rss) MB"
echo "--- panics in node.log ---"
grep -aE "^panic|SIGSEGV" node.log | tail -6 || true
