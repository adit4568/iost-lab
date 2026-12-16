#!/usr/bin/env bash
# Escalation round: sustained F3/F2 pressure and RPC edge cases on a live node.
set -u
export CGO_ENABLED=1
export CGO_CFLAGS="-I$PWD/vm/v8vm/v8/include/_linux_amd64"
export CGO_LDFLAGS="-L$PWD/vm/v8vm/v8/libv8/_linux_amd64"
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"

alive() { kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo dead; }
rss() { awk '/VmRSS/{printf "%.1f", $2/1024}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null || echo 0; }

NID=$(curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin)['network']['id'])" 2>/dev/null)
ADDR="/ip4/127.0.0.1/tcp/30000/p2p/$NID"
echo "peer id: $NID"
echo "baseline: state=$(alive) rss=$(rss) MB"

echo
echo "== F3 escalation: five 4.38 MB routing frames, 60k fake peers each =="
LIVE_ADDR="$ADDR" LIVE_MODE=route_loop LIVE_NPEERS=60000 LIVE_ITERS=5 LIVE_CHAIN=1020 \
  go test -tags live -count=1 ./p2p -run TestLiveNode -v 2>&1 | grep -aE "iter=|node_rss after|PASS|FAIL|panic" || true
echo "after F3 loop: state=$(alive) rss=$(rss) MB"

echo
echo "== F2 escalation: twelve 326-byte frames each declaring 213 MB =="
LIVE_ADDR="$ADDR" LIVE_MODE=snappy_loop LIVE_ITERS=12 LIVE_CHAIN=1020 \
  go test -tags live -count=1 ./p2p -run TestLiveNode -v 2>&1 | grep -aE "iter=|node_rss after|PASS|FAIL|panic" || true
echo "after F2 loop: state=$(alive) rss=$(rss) MB"

echo
echo "== RPC edge cases =="
q() { # path body label
  code=$(curl -s -m 20 -o /tmp/rpc.$$ -w '%{http_code}' -X POST "127.0.0.1:30001$1" -H 'Content-Type: application/json' -d "$2")
  printf '%-34s %s bytes=%s  ' "$1" "$code" "$(wc -c < /tmp/rpc.$$)"
  head -c 160 /tmp/rpc.$$ | tr '\n' ' '; echo
}
q /listContractStorage '{"id":"token.iost","limit":-1}'
q /listContractStorage '{"id":"token.iost","limit":-1000000000}'
q /getBatchContractStorage "{\"id\":\"token.iost\",\"keyFields\":[$(python3 -c 'import json;print(",".join(json.dumps({"key":"k%d"%i}) for i in range(500)))')],\"byLongestChain\":true}"
LONGKEY=$(python3 -c 'print("k"*8000)')
q /getContractStorage "{\"id\":\"token.iost\",\"key\":\"$LONGKEY\"}"
q /execTx '{"gas_ratio":1,"gas_limit":100,"actions":[{"contract":"token.iost","actionName":"transfer","data":"[\"a\",\"b\",\"1\",\"x\"]"}]}'
q /execTx '{"gas_ratio":1,"gas_limit":100,"actions":[{"contract":"system.iost","actionName":"setcode","data":"[\"x\"]"}]}'
echo "after RPC probes: state=$(alive) rss=$(rss) MB"
echo "--- node errors/panics in this window ---"
grep -aE "panic|SIGSEGV" node.log | tail -5 || true
