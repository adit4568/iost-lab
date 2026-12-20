#!/usr/bin/env bash
# zzvg: vote.iost + gas.iost value-domain probes (overflow, precision, duplicates)
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwvg --expiration 90)
rm -rf /tmp/iwvg; mkdir -p /tmp/iwvg
sep() { echo; echo "===== $* ====="; }
RPC() { curl -s -m 10 "127.0.0.1:30001/$1"; }
BAL() { RPC "getTokenBalance/$1/iost/true" | python3 -c "import sys,json;print(json.load(sys.stdin).get('balance'))" 2>/dev/null; }
tx() { local out; out=$("${IW[@]}" call "$1" "$2" "$3" --account admin --gas_limit 300000 2>&1); echo "$out" | tr '\n' ' ' | tail -c 400; echo; }
txr() { local out; out=$("${IW[@]}" call "$1" "$2" "$3" --account admin --gas_limit 300000 2>&1 | tr '\n' ' '); echo "$out" | grep -oE '[0-9]+' | tail -1; }

cat > /tmp/vg.yml <<YML
acc:
  id: producer000
  seckey: "1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageVG
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pVG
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
    path: logsVG
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageVG p2pVG logsVG; mkdir -p storageVG p2pVG logsVG
(./bin/iserver -f /tmp/vg.yml > nodeVG.log 2>&1 & echo $! > /tmp/nodeVG.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
sleep 1
echo "start admin iost=$(BAL admin)"

sep "G1 gas pledge 0"
tx gas.iost pledge '["admin","admin","0"]'
sep "G2 gas pledge 0.00000001 (below min)"
tx gas.iost pledge '["admin","admin","0.00000001"]'
sep "G3 gas pledge -50"
tx gas.iost pledge '["admin","admin","-50"]'
sep "G4 gas pledge 100"
tx gas.iost pledge '["admin","admin","100"]'; echo "admin iost=$(BAL admin)"
sep "G5 gas unpledge 100.00000001 (more than pledged)"
tx gas.iost unpledge '["admin","admin","100.00000001"]'
sep "G6 gas unpledge 0.00000001 (below min)"
tx gas.iost unpledge '["admin","admin","0.00000001"]'
sep "G7 gas unpledge -50"
tx gas.iost unpledge '["admin","admin","-50"]'
sep "G8 gas unpledge 50"
tx gas.iost unpledge '["admin","admin","50"]'; echo "admin iost=$(BAL admin)"
sep "G9 gas pledge huge 99999999999999999"
tx gas.iost pledge '["admin","admin","99999999999999999"]'
sep "G10 gas pledge 1e9 decimals 100.123456789 (9 decimals)"
tx gas.iost pledge '["admin","admin","100.123456789"]'
sep "G11 gas pledge for self twice 100"
tx gas.iost pledge '["admin","admin","100"]'; echo "admin iost=$(BAL admin)"

sep "V1 newVote standard"
V1=$(txr vote.iost newVote '["admin","d1",{"resultNumber":1,"minVote":"1","options":["a"],"freezeTime":0}]')
echo "V1=$V1"
sep "V2 vote amount 0.000000001 (below 8 decimals)"
tx vote.iost vote "[\"$V1\",\"admin\",\"a\",\"0.000000001\"]"
sep "V3 vote amount 1"
tx vote.iost vote "[\"$V1\",\"admin\",\"a\",\"1\"]"
sep "V4 vote amount 1e30 huge"
tx vote.iost vote "[\"$V1\",\"admin\",\"a\",\"1000000000000000000000000000000\"]"
sep "V5 unvote 0.5"
tx vote.iost unvote "[\"$V1\",\"admin\",\"a\",\"0.5\"]"
sep "V6 unvote 100 more than voted"
tx vote.iost unvote "[\"$V1\",\"admin\",\"a\",\"100\"]"
sep "V7 getResult"
RPC "getContractStorage?contract=vote.iost" >/dev/null; echo done

sep "V8 newVote duplicate options x,x"
V2=$(txr vote.iost newVote '["admin","dup",{"resultNumber":1,"minVote":"1","options":["x","x"],"freezeTime":0}]')
echo "V2=$V2"
tx vote.iost vote "[\"$V2\",\"admin\",\"x\",\"1\"]"
tx vote.iost getOption "[\"$V2\",\"x\"]"
tx vote.iost getResult "[\"$V2\"]"

sep "V9 newVote minVote abc"
tx vote.iost newVote '["admin","bad",{"resultNumber":1,"minVote":"abc","options":["a"],"freezeTime":0}]'
sep "V10 newVote minVote 0.000000001 (sub-precision)"
V3=$(txr vote.iost newVote '["admin","sub",{"resultNumber":1,"minVote":"0.000000001","options":["a"],"freezeTime":0}]')
echo "V3=$V3"
sep "V11 newVote freezeTime 9223372037 (huge, nanosecond overflow)"
V4=$(txr vote.iost newVote '["admin","bigfreeze",{"resultNumber":1,"minVote":"1","options":["a"],"freezeTime":9223372037}]')
echo "V4=$V4"
sep "V12 vote on huge freezeTime then unvote (freezeTime*1e9 overflow)"
tx vote.iost vote "[\"$V4\",\"admin\",\"a\",\"1\"]"
tx vote.iost unvote "[\"$V4\",\"admin\",\"a\",\"1\"]"
sep "V13 newVote freezeTime 1e15"
V5=$(txr vote.iost newVote '["admin","bigfreeze2",{"resultNumber":1,"minVote":"1","options":["a"],"freezeTime":1000000000000000}]')
echo "V5=$V5"
tx vote.iost vote "[\"$V5\",\"admin\",\"a\",\"1\"]"
tx vote.iost unvote "[\"$V5\",\"admin\",\"a\",\"1\"]"

sep "V14 newVote options empty array"
tx vote.iost newVote '["admin","empty",{"resultNumber":1,"minVote":"1","options":[],"freezeTime":0}]'
sep "V15 newVote option str non-string"
tx vote.iost newVote '["admin","nonstr",{"resultNumber":1,"minVote":"1","options":[1],"freezeTime":0}]'
sep "V16 newVote resultNumber 2000 and 2001"
tx vote.iost newVote '["admin","r2000",{"resultNumber":2000,"minVote":"1","options":["a"],"freezeTime":0}]'
tx vote.iost newVote '["admin","r2001",{"resultNumber":2001,"minVote":"1","options":["a"],"freezeTime":0}]'

sep "FINAL admin iost=$(BAL admin) alive=$(kill -0 $(cat /tmp/nodeVG.pid) 2>/dev/null && echo yes || echo no)"
tail -5 nodeVG.log | cut -c1-200
kill "$(cat /tmp/nodeVG.pid)" 2>/dev/null || true
echo "===== ZZVG DONE ====="
