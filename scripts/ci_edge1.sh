#!/usr/bin/env bash
# Round 66 edge battery on a local isolated node: token.iost / token721.iost / gas.iost / domain.iost
# argument-edge matrix. Records statusCode + message per call and node liveness after each group.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw
sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null; }
alive() { kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo dead; }
call1() { timeout 120 "${IW[@]}" call "$1" "$2" "$3" --account "$4" 2>&1 | grep -aE "statusCode|message" | head -3; }

cat > /tmp/edge1.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageE1
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pE1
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
    path: logsE1
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageE1 p2pE1 logsE1; mkdir -p storageE1 p2pE1 logsE1
(./bin/iserver -f /tmp/edge1.yml > nodeE1.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 100000 --account admin 2>&1 | tail -1
"${IW[@]}" call token.iost transfer '["iost","admin","producer000","100",""]' --account admin 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 10 --account producer000 2>&1 | tail -1
"${IW[@]}" sys ram-buy 20000 --account producer000 2>&1 | tail -1
"${IW[@]}" account create edgeacc --account admin --initial_balance 50 --initial_gas_pledge 40 --initial_ram 20000 2>&1 | tail -2
sep "baseline node $(alive) rss=$(rss)"

sep "T1 token.iost create negative totalSupply"
call1 token.iost create '["negts","admin",-1,"{\"decimal\":8}"]' admin
sep "node $(alive)"

sep "T2 token.iost create decimal 19"
call1 token.iost create '["dec19","admin",1000000,"{\"decimal\":19}"]' admin
sep "node $(alive)"

sep "T3 token.iost create decimal -1"
call1 token.iost create '["decneg","admin",1000000,"{\"decimal\":-1}"]' admin
sep "node $(alive)"

sep "T4 token.iost create normal then negative issue"
call1 token.iost create '["edgeA","admin",1000000,"{\"decimal\":8}"]' admin
call1 token.iost issue '["edgeA","admin","-5"]' admin
sep "node $(alive)"

sep "T5 token.iost transfer negative amount iost"
call1 token.iost transfer '["iost","admin","producer000","-5",""]' admin
sep "node $(alive)"

sep "T6 token.iost transfer zero amount iost"
call1 token.iost transfer '["iost","admin","producer000","0",""]' admin
sep "node $(alive)"

sep "T7 token.iost transfer to self"
call1 token.iost transfer '["iost","admin","admin","1",""]' admin
sep "node $(alive)"

sep "T8 token.iost transfer huge amount"
call1 token.iost transfer '["iost","admin","producer000","999999999999999999999",""]' admin
sep "node $(alive)"

sep "T9 token.iost transferFreeze ftime negative"
call1 token.iost transferFreeze '["iost","admin","producer000","1","-1",""]' admin
sep "node $(alive)"

sep "T10 token.iost transferFreeze ftime 0"
call1 token.iost transferFreeze '["iost","admin","producer000","1","0",""]' admin
sep "node $(alive)"

sep "T11 token.iost unknown token transfer"
call1 token.iost transfer '["nosuchtoken","admin","producer000","1",""]' admin
sep "node $(alive)"

sep "T12 gas.iost pledge zero"
call1 gas.iost pledge '["admin","admin","0"]' admin
sep "node $(alive)"

sep "T13 gas.iost pledge negative"
call1 gas.iost pledge '["admin","admin","-5"]' admin
sep "node $(alive)"

sep "T14 gas.iost unpledge more than pledged"
call1 gas.iost unpledge '["admin","admin","999999"]' admin
sep "node $(alive)"

sep "T15 token721 create + ownerOf nonexistent token"
call1 token721.iost create '["edge7","admin",5]' admin
call1 token721.iost ownerOf '["edge7","nosuchtoken"]' admin
sep "node $(alive)"

sep "T16 token721 tokenOfOwnerByIndex index 1 on empty owner"
call1 token721.iost tokenOfOwnerByIndex '["edge7","admin",1]' admin
sep "node $(alive)"

sep "T17 domain.iost link short url"
call1 domain.iost link '["a.b","ContractFake"]' admin
sep "node $(alive)"

sep "T18 domain.iost transfer unowned url"
call1 domain.iost transfer '["unowned.url","edgeacc"]' admin
sep "node $(alive)"

sep "T19 token.iost transfer iost as edgeacc (no balance)"
call1 token.iost transfer '["iost","edgeacc","admin","1000",""]' edgeacc
sep "node $(alive)"

sep "T20 token.iost transfer iost as edgeacc negative"
call1 token.iost transfer '["iost","edgeacc","admin","-1000",""]' edgeacc
sep "node $(alive) final rss=$(rss)"

sep "panic scan"
grep -aiE "^panic|runtime error|fatal" nodeE1.log | head -10
sep "done"
