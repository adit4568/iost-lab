#!/usr/bin/env bash
# Gas metering bypass v2: unicode-escaped identifier \u005fIOSTInstruction_counter passes the token check,
# escodegen normalises it to the real name, contract then overwrites incr.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw
sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null; }
alive() { kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo dead; }

cat > /tmp/b5.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageF
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pF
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
    path: logsF
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageF p2pF logsF; mkdir -p storageF p2pF logsF
(./bin/iserver -f /tmp/b5.yml > nodeF.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 100000 --account admin 2>&1 | tail -1

sep "publish B2"
OUT=$("${IW[@]}" publish scripts/b4.js scripts/b4.js.abi --account admin 2>&1)
echo "$OUT" | tail -6
CON=$(echo "$OUT" | grep -o 'Contract[1-9A-HJ-NP-Za-km-z]\{20,\}' | tail -1)
echo "CON=$CON"
sleep 3

callx() {
  local t0=$(date +%s%N)
  local out
  out=$(timeout 120 "${IW[@]}" call "$CON" "$2" "$3" --account admin 2>&1)
  local t1=$(date +%s%N)
  echo "[$1] ms=$(( (t1-t0)/1000000 ))"
  echo "$out" | grep -aE "statusCode|message|\"gasUsage\"|\"returns\"|returns" | head -6
}
callx() {
  local t0=$(date +%s%N)
  local out
  out=$(timeout 120 "${IW[@]}" call "$CON" "$2" "$3" --account admin 2>&1)
  local t1=$(date +%s%N)
  echo "[$1] ms=$(( (t1-t0)/1000000 ))"
  echo "$out" | grep -aE "statusCode|message|\"gasUsage\"" | head -6
}
sep "rss before $(rss) kB node=$(alive)"

calllow() { # label method args gaslimit
  local t0=$(date +%s%N)
  local out
  out=$(timeout 120 "${IW[@]}" call "$CON" "$2" "$3" --account admin --gas_limit "$4" 2>&1)
  local t1=$(date +%s%N)
  echo "[$1 gas_limit=$4] ms=$(( (t1-t0)/1000000 ))"
  echo "$out" | grep -aE "statusCode|message|\"gasUsage\"" | head -8
}

sep "A) burn(20000000) with gas_limit=6000 (min allowed)"
calllow burn_min burn '[20000000]' 6000

sep "B) burn(20000000) with gas_limit=1000000 (default)"
calllow burn_def burn '[20000000]' 1000000

sep "C) burn(20000000) with gas_limit=5000 (below min -> reject)"
calllow burn_low burn '[20000000]' 5000

sep "D) burn(2000000) SUCCESS with gas_limit=6000 (finite work under deadline)"
calllow burn_small burn '[2000000]' 6000

sep "final node=$(alive) rss=$(rss) kB"
sep "block et lines"
grep -E "Generate block" nodeF.log | grep -E "et:([5-9][0-9]|[0-9]{3,})ms" | tail -6
grep -iE "gas limit illegal" nodeF.log | tail -2
