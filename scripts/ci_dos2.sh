#!/usr/bin/env bash
# Saturation test: N concurrent unauthenticated /debug/blockchain/ requests vs RPC availability.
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
nproc=$(nproc); echo "cores=$nproc"

sep "baseline"
for _ in 1 2 3; do echo "  rpc $(probe 5)"; done
echo "  rss=$(rss)"

for N in 8 16 32; do
  sep "$N concurrent unbounded requests (range=1-9223372036854775807)"
  C0=$(cpu)
  for i in $(seq 1 $N); do curl -s -m 40 "http://127.0.0.1:30003/debug/blockchain/?range=1-9223372036854775807" -o /dev/null & done
  sleep 5
  FAILS=0
  for _ in $(seq 1 10); do R=$(probe 3); echo "  rpc $R"; case "$R" in FAIL*) FAILS=$((FAILS+1));; esac; done
  sleep 5; C1=$(cpu)
  echo "  cpu_core_seconds_10s=$(( (C1-C0)/100 ))  rpc_failures=$FAILS/10  rss=$(rss)"
  pkill -f "debug/blockchain" 2>/dev/null; sleep 3
  echo "  after release: rpc $(probe 5) $(probe 5) $(probe 5)"
done

sep "node alive"
curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | head -c 160; echo
echo "final rss=$(rss)"
