#!/usr/bin/env bash
# Availability check: N aborted /debug/blockchain/ requests, then RPC + block production.
set -u
sep() { echo; echo "===== $* ====="; }
cpu() { awk '{print $14+$15}' /proc/$(cat /tmp/node.pid)/stat 2>/dev/null; }
rss() { awk '/VmRSS/{print $2/1024" MB"}' /proc/$(cat /tmp/node.pid)/status 2>/dev/null; }
probe() { /usr/bin/env python3 - "$1" <<'PY'
import sys,time,urllib.request
to=float(sys.argv[1]); s=time.time()
try:
    urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:30001/getChainInfo",data=b"{}",method="POST"),timeout=to).read()
    print(f"{(time.time()-s)*1000:.0f}")
except Exception as e:
    print(f"FAIL:{type(e).__name__}")
PY
}
head_of() { curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -o '"head_block":"[0-9]*"' | tr -dc '0-9'; }

sep "node"
if ! curl -s -m 3 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block; then
  (./bin/iserver -f /tmp/iserver.yml >> dos5.log 2>&1 & echo $! > /tmp/node.pid)
  for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
fi
echo "cores=$(nproc) rss=$(rss) head=$(head_of)"
echo "baseline: $(probe 5) $(probe 5) $(probe 5) ms"

N=${1:-200}
sep "$N aborted requests (client gives up after 1 s)"
for i in $(seq 1 $N); do curl -s -m 1 "http://127.0.0.1:30003/debug/blockchain/?range=1-9223372036854775807" -o /dev/null; done
sleep 2

sep "after"
echo "goroutines: $(curl -s -m 5 'http://127.0.0.1:30003/debug/pprof/goroutine?debug=1' | head -1)"
C0=$(cpu); H0=$(head_of); sleep 10; C1=$(cpu); H1=$(head_of)
echo "cpu_core_seconds_10s=$(( (C1-C0)/100 ))  blocks_mined_in_10s=$(( H1-H0 ))  rss=$(rss)"
F=0
for _ in $(seq 1 10); do R=$(probe 5); echo "  rpc $R"; case "$R" in FAIL*) F=$((F+1));; esac; done
echo "rpc_failures=$F/10"
echo "head=$(head_of)"
