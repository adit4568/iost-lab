#!/usr/bin/env bash
# zzvg: vote.iost value-domain probes with correct voteId capture (run 2)
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwvg --expiration 90)
rm -rf /tmp/iwvg; mkdir -p /tmp/iwvg
sep() { echo; echo "===== $* ====="; }
RPC() { curl -s -m 10 "127.0.0.1:30001/$1"; }
BAL() { RPC "getTokenBalance/$1/iost/true" | python3 -c "import sys,json;print(json.load(sys.stdin).get('balance'))" 2>/dev/null; }
tx() { local out; out=$("${IW[@]}" call "$1" "$2" "$3" --account admin --gas_limit 300000 2>&1); echo "$out" | tr '\n' ' ' | tail -c 400; echo; }
newvote() { local out; out=$("${IW[@]}" call vote.iost newVote "$1" --account admin --gas_limit 300000 2>&1 | tr '\n' ' '); echo "$out" > /tmp/nv.out; python3 scripts/vg_id.py /tmp/nv.out; echo "   >> $(echo "$out" | tail -c 240)" >&2; }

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

sep "V1 newVote standard minVote=1"
V1=$(newvote '["admin","d1",{"resultNumber":1,"minVote":"1","options":["a"],"freezeTime":0}]')
echo "V1=$V1"
sep "V2 vote 0.000000001 sub-precision"
tx vote.iost vote "[\"$V1\",\"admin\",\"a\",\"0.000000001\"]"
sep "V3 vote 1"
tx vote.iost vote "[\"$V1\",\"admin\",\"a\",\"1\"]"
sep "V4 vote huge 1e30"
tx vote.iost vote "[\"$V1\",\"admin\",\"a\",\"1000000000000000000000000000000\"]"
sep "V5 vote 2 more (total 3)"
tx vote.iost vote "[\"$V1\",\"admin\",\"a\",\"2\"]"
sep "V6 unvote 0.5 (sub-precision OK)"
tx vote.iost unvote "[\"$V1\",\"admin\",\"a\",\"0.5\"]"
sep "V7 unvote 100 more than voted"
tx vote.iost unvote "[\"$V1\",\"admin\",\"a\",\"100\"]"
sep "V8 unvote 2.5 rest"
tx vote.iost unvote "[\"$V1\",\"admin\",\"a\",\"2.5\"]"
sep "V9 newVote duplicate options x,x"
V2=$(newvote '["admin","dup",{"resultNumber":1,"minVote":"1","options":["x","x"],"freezeTime":0}]')
echo "V2=$V2"
tx vote.iost vote "[\"$V2\",\"admin\",\"x\",\"1\"]"
sep "V10 newVote minVote abc (non numeric)"
V3=$(newvote '["admin","bad",{"resultNumber":1,"minVote":"abc","options":["a"],"freezeTime":0}]')
echo "V3=$V3"
sep "V11 vote on minVote abc with 1 (cmp NaN?)"
tx vote.iost vote "[\"$V3\",\"admin\",\"a\",\"1\"]"
sep "V12 newVote freezeTime 9223372037 (ns overflow boundary)"
V4=$(newvote '["admin","bigfreeze",{"resultNumber":1,"minVote":"1","options":["a"],"freezeTime":9223372037}]')
echo "V4=$V4"
sep "V13 vote 1 on V4 then unvote 1 (freezeTime*1e9 overflows int64)"
tx vote.iost vote "[\"$V4\",\"admin\",\"a\",\"1\"]"
tx vote.iost unvote "[\"$V4\",\"admin\",\"a\",\"1\"]"
sep "V14 newVote freezeTime 1e15"
V5=$(newvote '["admin","bigfreeze2",{"resultNumber":1,"minVote":"1","options":["a"],"freezeTime":1000000000000000}]')
echo "V5=$V5"
tx vote.iost vote "[\"$V5\",\"admin\",\"a\",\"1\"]"
tx vote.iost unvote "[\"$V5\",\"admin\",\"a\",\"1\"]"
sep "V15 newVote options empty"
V6=$(newvote '["admin","empty",{"resultNumber":1,"minVote":"1","options":[],"freezeTime":0}]')
echo "V6=$V6"
sep "V16 newVote minVote huge 1e30"
V7=$(newvote '["admin","bigmin",{"resultNumber":1,"minVote":"1000000000000000000000000000000","options":["a"],"freezeTime":0}]')
echo "V7=$V7"
sep "V17 vote 1 on bigmin"
tx vote.iost vote "[\"$V7\",\"admin\",\"a\",\"1\"]"
sep "V18 duplicate-option vote: getOption x"
tx vote.iost getOption "[\"$V2\",\"x\"]"
sep "V19 delete vote V1 by admin"
tx vote.iost delVote "[\"$V1\"]"
sep "V20 vote on deleted V1"
tx vote.iost vote "[\"$V1\",\"admin\",\"a\",\"1\"]"

sep "FINAL admin iost=$(BAL admin) alive=$(kill -0 $(cat /tmp/nodeVG.pid) 2>/dev/null && echo yes || echo no)"
tail -5 nodeVG.log | cut -c1-200
kill "$(cat /tmp/nodeVG.pid)" 2>/dev/null || true
echo "===== ZZVG2 DONE ====="
