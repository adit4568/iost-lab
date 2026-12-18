#!/usr/bin/env bash
# abipanic: system.iost/setCode given a JSON contract with info.lang="native" and abi=[null].
# json.Unmarshal makes c.Info.Abi = [nil]; Validate() returns nil immediately for lang "native";
# checkAmountLimitValid then evaluates len(abi.AmountLimit) on the nil element.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwa --expiration 90)
rm -rf /tmp/iwa; mkdir -p /tmp/iwa
sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null; }
alive() { kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo dead; }

cat > /tmp/abipanic2.yml <<YML
acc:
  id: producer000
  seckey: "1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageABI2
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pABI2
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
    path: logsABI2
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageABI2 p2pABI2 logsABI2; mkdir -p storageABI2 p2pABI2 logsABI2
(./bin/iserver -f /tmp/abipanic2.yml > nodeABI2.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 100000 --account admin 2>&1 | tail -1

sep "A) control publish (valid js contract b2)"
"${IW[@]}" publish scripts/b2.js scripts/b2.js.abi --account admin 2>&1 | tail -3
sleep 4
sep "node $(alive)"

sep "B) fresh account plain000 (funded by admin, no role)"
timeout 120 "${IW[@]}" account create plain000 --account admin --initial_balance 100 --initial_gas_pledge 60 --initial_ram 20000 2>&1 | tail -3
sep "node $(alive)"

sep "B2) craft bad contract json: lang=native abi=[null]"
printf 'x' > /tmp/badnil.js
printf '%s' '{"lang":"native","version":"1.0.0","abi":[null]}' > /tmp/badnil.abi
cat /tmp/badnil.abi; echo
OUT=$(timeout 120 "${IW[@]}" publish /tmp/badnil.js /tmp/badnil.abi --account plain000 2>&1)
echo "$OUT" | tail -6
sleep 4
sep "node $(alive) rss=$(rss) kB"

sep "C) panic lines"
grep -aiE "panic|nil pointer|checkAmountLimitValid" nodeABI2.log | head -8
grep -a -A 6 "panic:" nodeABI2.log | head -14
