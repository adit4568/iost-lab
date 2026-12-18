#!/usr/bin/env bash
# token721 ownerOf reserve-field tokenID: the info map stores non-string fields
# (T721issuer string, supply int64, totalSupply int64). Passing a reserve field
# name as tokenID hits tmp.(string) on an int64 -> panic?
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

cat > /tmp/t721f.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageT6
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pT6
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
    path: logsT6
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageT6 p2pT6 logsT6; mkdir -p storageT6 p2pT6 logsT6
(./bin/iserver -f /tmp/t721f.yml > nodeT6.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 100000 --account admin 2>&1 | tail -1
"${IW[@]}" call token.iost transfer '["iost","admin","producer000","100",""]' --account admin 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 10 --account producer000 2>&1 | tail -1
"${IW[@]}" sys ram-buy 20000 --account producer000 2>&1 | tail -1

sep "A) create token721 symbol"
call1 token721.iost create '["ownres","producer000",5]' producer000
sep "node $(alive)"

sep "B) control: issue one token then ownerOf tokenID 0"
call1 token721.iost issue '["ownres","producer000","{}"]' producer000
call1 token721.iost ownerOf '["ownres","0"]' producer000
sep "node $(alive)"

sep "C) ownerOf with tokenID = totalSupply (reserve field, int64 value)"
call1 token721.iost ownerOf '["ownres","totalSupply"]' producer000
sleep 3
sep "node $(alive) rss=$(rss) kB"

sep "D) ownerOf with tokenID = supply (reserve field, int64 value)"
call1 token721.iost ownerOf '["ownres","supply"]' producer000
sleep 3
sep "node $(alive) rss=$(rss) kB"

sep "E) tokenMetadata with tokenID = totalSupply"
call1 token721.iost tokenMetadata '["ownres","totalSupply"]' producer000
sleep 3
sep "node $(alive) final rss=$(rss) kB"

sep "panic lines"
grep -aiE "panic|interface conversion|out of range" nodeT6.log | head -10
sep "RPC alive check"
curl -s -m 3 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | head -c 200; echo
