#!/usr/bin/env bash
# t721g: same panic, but triggered by a plain funded account with no role in the
# token symbol (proves no witness/admin permission is needed); also control with
# tokenID 0 in the same account.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw
sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null; }
alive() { kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo dead; }
call1() { timeout 120 "${IW[@]}" call "$1" "$2" "$3" --account "$4" 2>&1 | grep -aE "statusCode|message|returns" | head -6; }

cat > /tmp/t721g.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageT7
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pT7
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
    path: logsT7
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageT7 p2pT7 logsT7; mkdir -p storageT7 p2pT7 logsT7
(./bin/iserver -f /tmp/t721g.yml > nodeT7.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 100000 --account admin 2>&1 | tail -1
"${IW[@]}" call token.iost transfer '["iost","admin","producer000","100",""]' --account admin 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 10 --account producer000 2>&1 | tail -1
"${IW[@]}" sys ram-buy 20000 --account producer000 2>&1 | tail -1

sep "A) producer000 creates token721 symbol ownres2 and issues token 0"
call1 token721.iost create '["ownres2","producer000",5]' producer000
call1 token721.iost issue '["ownres2","producer000","{}"]' producer000
sep "node $(alive)"

sep "B) fresh account plain000 (no relation to symbol) funded by admin"
timeout 120 "${IW[@]}" account create plain000 --account admin --initial_balance 100 --initial_gas_pledge 60 --initial_ram 20000 2>&1 | tail -3
sep "node $(alive)"

sep "C) control: plain000 calls ownerOf tokenID 0"
call1 token721.iost ownerOf '["ownres2","0"]' plain000
sep "node $(alive)"

sep "D) plain000 calls ownerOf tokenID totalSupply"
call1 token721.iost ownerOf '["ownres2","totalSupply"]' plain000
sleep 3
sep "node $(alive) rss=$(rss) kB"

sep "panic lines"
grep -aiE "panic|interface conversion" nodeT7.log | head -6
grep -a -A 4 "panic: interface conversion" nodeT7.log | head -8
