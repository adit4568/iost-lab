#!/usr/bin/env bash
# Does an aborted /debug/blockchain/ request keep burning CPU after the client disconnects?
set -u
sep() { echo; echo "===== $* ====="; }
cpu() { awk '{print $14+$15}' /proc/$(cat /tmp/node.pid)/stat 2>/dev/null; }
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
goroutines() { curl -s -m 5 "http://127.0.0.1:30003/debug/pprof/goroutine?debug=1" | head -1; }

sep "node"
if ! curl -s -m 3 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block; then
  (./bin/iserver -f /tmp/iserver.yml >> dos4.log 2>&1 & echo $! > /tmp/node.pid)
  for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
fi

sep "baseline"
echo "  $(goroutines)"; for _ in 1 2 3; do echo "  rpc $(probe 5)"; done
C0=$(cpu); sleep 10; C1=$(cpu); echo "  idle cpu_core_seconds_10s=$(( (C1-C0)/100 ))"

sep "one request, client aborts after 1 s"
curl -s -m 1 "http://127.0.0.1:30003/debug/blockchain/?range=1-9223372036854775807" -o /dev/null || echo "  client aborted (expected)"
sleep 2
echo "  $(goroutines)"
C0=$(cpu); sleep 10; C1=$(cpu); echo "  cpu_core_seconds_10s_after_abort=$(( (C1-C0)/100 ))"
for _ in 1 2 3; do echo "  rpc $(probe 5)"; done

sep "20 aborted requests"
for i in $(seq 1 20); do curl -s -m 1 "http://127.0.0.1:30003/debug/blockchain/?range=1-9223372036854775807" -o /dev/null; done
sleep 2
echo "  $(goroutines)"
C0=$(cpu); sleep 10; C1=$(cpu); echo "  cpu_core_seconds_10s_after_20_aborts=$(( (C1-C0)/100 ))"
F=0
for _ in $(seq 1 10); do R=$(probe 5); echo "  rpc $R"; case "$R" in FAIL*) F=$((F+1));; esac; done
echo "  rpc_failures=$F/10"
echo "  head=$(curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -o '"head_block":"[0-9]*"')"
