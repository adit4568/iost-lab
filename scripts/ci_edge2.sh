#!/usr/bin/env bash
# Round 67: token.iost v6 create matrix with the CORRECT json arg type (raw object, not string),
# plus token721 issue/supply edges. Local isolated node, chainid 1020.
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

cat > /tmp/edge2.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageE2
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pE2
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
    path: logsE2
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageE2 p2pE2 logsE2; mkdir -p storageE2 p2pE2 logsE2
(./bin/iserver -f /tmp/edge2.yml > nodeE2.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 100000 --account admin 2>&1 | tail -1
"${IW[@]}" call token.iost transfer '["iost","admin","producer000","100",""]' --account admin 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 10 --account producer000 2>&1 | tail -1
"${IW[@]}" sys ram-buy 20000 --account producer000 2>&1 | tail -1
sep "baseline node $(alive) rss=$(rss)"

sep "T1 create correct json config decimal 8, totalSupply 1000000"
call1 token.iost create '["edgea","admin",1000000,{"decimal":8}]' admin
sep "node $(alive)"

sep "T2 create negative totalSupply"
call1 token.iost create '["edgeneg","admin",-1,{"decimal":8}]' admin
sep "node $(alive)"

sep "T3 create decimal 19"
call1 token.iost create '["dec19","admin",1000000,{"decimal":19}]' admin
sep "node $(alive)"

sep "T4 create decimal -1"
call1 token.iost create '["decneg","admin",1000000,{"decimal":-1}]' admin
sep "node $(alive)"

sep "T5 create decimal as string"
call1 token.iost create '["decstr","admin",1000000,{"decimal":"8"}]' admin
sep "node $(alive)"

sep "T6 create decimal 1e19 (float64 to int overflow)"
call1 token.iost create '["dechuge","admin",1000000,{"decimal":1e19}]' admin
sep "node $(alive)"

sep "T7 create decimal 18.9 (float truncation)"
call1 token.iost create '["decfrac","admin",1000000,{"decimal":18.9}]' admin
sep "node $(alive)"

sep "T8 create empty config {} (default decimal)"
call1 token.iost create '["defcfg","admin",1000000,{}]' admin
sep "node $(alive)"

sep "T9 issue negative on edgea"
call1 token.iost issue '["edgea","admin","-5"]' admin
sep "node $(alive)"

sep "T10 issue more than totalSupply"
call1 token.iost issue '["edgea","admin","999999999999999999999"]' admin
sep "node $(alive)"

sep "T11 issue to empty string account"
call1 token.iost issue '["edgea","","1"]' admin
sep "node $(alive)"

sep "T12 transfer to contract-format account"
call1 token.iost transfer '["iost","admin","ContractFake","1",""]' admin
sep "node $(alive)"

sep "T13 transfer memo 1000 chars"
MEMO=$(printf 'm%.0s' $(seq 1 1000))
call1 token.iost transfer "[\"iost\",\"admin\",\"producer000\",\"1\",\"$MEMO\"]" admin
sep "node $(alive)"

sep "T14 token721 create negative totalSupply + issue"
call1 token721.iost create '["nftneg","admin",-1]' admin
call1 token721.iost issue '["nftneg","admin","{\"a\":1}"]' admin
sep "node $(alive)"

sep "T15 token721 issue over supply"
call1 token721.iost create '["nftcap","admin",1]' admin
call1 token721.iost issue '["nftcap","admin","{\"a\":1}"]' admin
call1 token721.iost issue '["nftcap","admin","{\"a\":2}"]' admin
sep "node $(alive)"

sep "T16 token721 transfer to self / nonexistent token"
call1 token721.iost transfer '["nftcap","nosuchtoken","producer000"]' admin
sep "node $(alive)"

sep "T17 token721 tokenMetadata nonexistent"
call1 token721.iost tokenMetadata '["nftcap","nosuchtoken"]' admin
sep "node $(alive)"

sep "T18 token721 balanceOf nonexistent owner"
call1 token721.iost balanceOf '["nftcap","nosuchowner"]' admin
sep "node $(alive)"

sep "T19 gas.iost pledge 1e30 string"
call1 gas.iost pledge '["admin","admin","1000000000000000000000000000000"]' admin
sep "node $(alive)"

sep "T20 gas.iost unpledge negative"
call1 gas.iost unpledge '["admin","admin","-1"]' admin
sep "node $(alive) final rss=$(rss)"

sep "panic scan"
grep -aiE "^panic|runtime error|fatal" nodeE2.log | head -10
sep "done"
