#!/usr/bin/env bash
# token721.iost tokenOfOwnerByIndex negative index -> slice panic (node crash?)
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw
sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null; }
alive() { kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo dead; }

cat > /tmp/t721.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageT
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pT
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
    path: logsT
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageT p2pT logsT; mkdir -p storageT p2pT logsT
(./bin/iserver -f /tmp/t721.yml > nodeT.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 100000 --account admin 2>&1 | tail -1

sep "node $(alive) before"
sep "A) create token721 symbol"
timeout 120 "${IW[@]}" call token721.iost create '["negidx","admin",10]' --account admin 2>&1 | grep -aE "statusCode|message|\"returns\"" | head -4
sep "node $(alive) after create"
sep "B) tokenOfOwnerByIndex with index -1 (owner has 0 tokens)"
timeout 120 "${IW[@]}" call token721.iost tokenOfOwnerByIndex '["negidx","nobody",-1]' --account admin 2>&1 | grep -aE "statusCode|message|\"returns\"" | head -4
sleep 2
sep "node $(alive) after negative index"
sep "C) control: index 0 (empty owner list -> should be out of range error)"
timeout 120 "${IW[@]}" call token721.iost tokenOfOwnerByIndex '["negidx","nobody",0]' --account admin 2>&1 | grep -aE "statusCode|message|\"returns\"" | head -4
sleep 2
sep "node $(alive) final rss=$(rss) kB"
sep "panic lines"
grep -aiE "panic|index out of range|goroutine" nodeT.log | head -20
sep "tail"
tail -20 nodeT.log
