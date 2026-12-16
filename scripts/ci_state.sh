#!/usr/bin/env bash
# State persistence + gateway methods + memory growth, isolated local chain.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw

sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2/1024" MB"}' /proc/$(cat /tmp/node.pid)/status 2>/dev/null || echo dead; }

sep "import + fund"
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" transfer producer000 20 --account admin 2>&1 | tail -2

sep "gateway methods"
echo "getAccount:      $(curl -s -m 5 -X POST 127.0.0.1:30001/getAccount -d '{"name":"admin"}' | head -c 300)"
echo "getTokenBalance: $(curl -s -m 5 -X POST 127.0.0.1:30001/getTokenBalance -d '{"account":"producer000","token":"iost"}' | head -c 300)"
echo "getChainInfo:    $(curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | head -c 300)"

sep "RSS baseline"
echo "rss before: $(rss)"

sep "100 ordinary transfers"
for i in $(seq 1 100); do "${IW[@]}" transfer producer000 0.00000001 --account admin >/dev/null 2>&1; done
sleep 4; echo "rss after 100: $(rss)"

sep "another 100 transfers"
for i in $(seq 1 100); do "${IW[@]}" transfer producer000 0.00000001 --account admin >/dev/null 2>&1; done
sleep 4; echo "rss after 200: $(rss)"

sep "hard kill then restart"
curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | head -c 250; echo
kill -9 "$(cat /tmp/node.pid)"; sleep 3
echo "after kill: $(kill -0 $(cat /tmp/node.pid) 2>/dev/null && echo alive || echo dead)"
(./bin/iserver -f /tmp/iserver.yml >> node2.log 2>&1 & echo $! > /tmp/node.pid)
sleep 45
echo "restarted: $(kill -0 $(cat /tmp/node.pid) 2>/dev/null && echo alive || echo dead) rss=$(rss)"

sep "post-restart balance + node info"
"${IW[@]}" balance producer000 2>&1 | grep -aE "balanceString|ERROR" | head -3
curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | head -c 300; echo

sep "restart log errors"
grep -aiE "panic|fatal|corrupt|undo|recover" node2.log | tail -25
