#!/usr/bin/env bash
# Uncharged builtin probe: Object.keys / JSON.stringify on large object.
# Hypothesis: environment.js leaves Object.* and JSON.stringify un-wrapped, so the
# JS instruction counter (the only gas source) does not charge the O(n) C++ work.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw
sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null; }
alive() { kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo dead; }

cat > /tmp/obj.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageO
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pO
  inboundConn: 20
  outboundConn: 10
  adminPort: 30005
rpc:
  enable: true
  gatewayaddr: 127.0.0.1:30001
  grpcaddr: 127.0.0.1:30002
  trytx: false
  exectx: false
  allowOrigins:
    - "*"
debug:
  listenaddr: 127.0.0.1:30003
log:
  filelog:
    path: logsO
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageO p2pO logsO; mkdir -p storageO p2pO logsO
(./bin/iserver -f /tmp/obj.yml > nodeO.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 100000 --account admin 2>&1 | tail -1

sep "publish ObjProbe"
OUT=$("${IW[@]}" publish scripts/objprobe.js scripts/objprobe.js.abi --account admin 2>&1)
echo "$OUT" | tail -6
CON=$(echo "$OUT" | grep -o 'Contract[1-9A-HJ-NP-Za-km-z]\{20,\}' | tail -1)
echo "CON=$CON"
sleep 3

callx() {
  local t0=$(date +%s%N)
  local out
  out=$(timeout 300 "${IW[@]}" call "$CON" "$2" "$3" --account admin 2>&1)
  local t1=$(date +%s%N)
  echo "[$1] ms=$(( (t1-t0)/1000000 ))"
  echo "$out" | grep -aE "statusCode|message|\"gasUsage\"|\"returns\"|returns" | head -6
}


sep "concurrent timeout-burn tx x8"
for i in 1 2 3 4 5 6 7 8; do
  ( timeout 300 "./bin/iwallet" -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90 call "$CON" keys '[5000,600]' --account admin > /tmp/c$i.out 2>&1; echo "k$i rc=$?" ) &
done
wait
for i in 1 2 3 4 5 6 7 8; do echo "--- call $i"; grep -aE "statusCode|gasUsage|message" /tmp/c$i.out | head -3; done

sep "head timeline 20 s"
for i in $(seq 1 20); do sleep 1; echo -n "t=$i "; curl -s -m 3 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | python3 -c "import sys,json;d=json.load(sys.stdin);print('head',d.get('head_block'),'lib',d.get('lib_block'))" 2>/dev/null || echo down; done

sep "block et spike lines"
grep -E "Generate block" nodeO.log | tail -40 | awk '{print $6, $NF}'
echo "max et:"; grep -oE "et:[0-9]+ms" nodeO.log | sed 's/et://;s/ms//' | sort -n | tail -5
sep "node $(alive) rss=$(rss) kB"
