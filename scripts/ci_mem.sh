#!/usr/bin/env bash
# Memory behaviour: successful vs failing tx, idle GC, heap profile top.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw

sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2/1024" MB"}' /proc/$(cat /tmp/node.pid)/status 2>/dev/null || echo dead; }
heap() { curl -s -m 15 "127.0.0.1:30003/debug/pprof/heap?debug=1" | head -14; }

sep "setup"
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin >/dev/null 2>&1
"${IW[@]}" transfer producer000 20 --account admin >/dev/null 2>&1
sleep 5
sep "baseline"
echo "rss: $(rss)"; heap

sep "200 successful transfers"
for i in $(seq 1 200); do "${IW[@]}" transfer producer000 0.00000001 --account admin >/dev/null 2>&1; done
sleep 5; echo "rss after 200 ok: $(rss)"

sep "idle 90s (GC window)"
sleep 90
echo "rss after idle: $(rss)"; heap

sep "200 failing actions (invalid amount, cheap reject)"
for i in $(seq 1 200); do "${IW[@]}" call noSuchContract.iost number '[]' --account admin >/dev/null 2>&1; done
sleep 5; echo "rss after 200 failed: $(rss)"

sep "idle again 60s"
sleep 60
echo "rss final: $(rss)"; heap
