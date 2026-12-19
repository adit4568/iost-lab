#!/usr/bin/env bash
# zzgw: grpc-gateway HTTP payload fuzz (post-R182 lane 5) -- correct verbs (POST for range/storage/list)
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
GW=http://127.0.0.1:30001
PIDF=/tmp/nodeGW2.pid
pid() { cat "$PIDF" 2>/dev/null; }
alive() { kill -0 "$(pid)" 2>/dev/null && echo yes || echo no; }
head_blk() { curl -s -m 5 -X POST $GW/getChainInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin).get('head_block'))" 2>/dev/null; }

cat > /tmp/gw.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageGW2
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pGW2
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
    path: logsGW2
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageGW2 p2pGW2 logsGW2; mkdir -p storageGW2 p2pGW2 logsGW2
(./bin/iserver -f /tmp/gw.yml > nodeGW2.log 2>&1 & echo $! > "$PIDF")
for _ in $(seq 1 60); do curl -s -m 2 -X POST $GW/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6

hit() { # label method path [data]
  local label=$1 m=$2 p=$3 d=${4:-}
  local code body
  if [ -n "$d" ]; then
    code=$(curl -s -m 20 -o /tmp/gwb -w '%{http_code}' -X "$m" -H 'Content-Type: application/json' --data-binary "$d" "$GW$p")
  else
    code=$(curl -s -m 20 -o /tmp/gwb -w '%{http_code}' -X "$m" "$GW$p")
  fi
  body=$(head -c 150 /tmp/gwb | tr '\n' ' ')
  echo "[$label] $m $p $d -> $code | $body | alive=$(alive)"
}

echo "===== baseline ====="
hit base GET /getChainInfo

echo "===== zzgw2: remaining gateway route patterns ====="
hit tok1 GET /getTokenInfo/iost/true
hit tok2 GET /getTokenInfo//true
hit tok3 GET /getTokenInfo/%00/true
hit tok4 GET /getTokenInfo/$(python3 -c 'print("A"*500)')/true
hit tok5 GET /getTokenInfo/iost/false
hit tb1 GET /getTokenBalance/admin/iost/true
hit tb2 GET /getTokenBalance//iost/true
hit tb3 GET /getTokenBalance/admin//true
hit tb4 GET /getTokenBalance/%20/%20/true
hit t721a GET /getToken721Balance/admin/x/true
hit t721b GET /getToken721Metadata/x/y/true
hit t721c GET /getToken721Owner/x/y/true
hit t721d GET /getToken721Owner/%00/%00/false
hit acc1 GET /getAccount/admin/true
hit acc2 GET /getAccount//true
hit acc3 GET /getAccount/$(python3 -c 'print("a"*400)')/true
hit bh1 GET /getBlockByHash/zzz/true
hit bh2 GET /getBlockByHash/%00/false
hit bh3 GET /getBlockByHash/$(python3 -c 'print("A"*1000)')/true
hit txc1 GET /getTxReceiptByTxHash/zzz
hit txc2 GET /getTxReceiptByTxHash/%00
hit con1 GET /getContract/auth.iost/true
hit con2 GET /getContract/../true
hit con3 GET /getContract/%00/true
hit cv1 GET /getContractVote/auth.iost/true
hit cb1 GET /getCandidateBonus/producer000/true
hit vb1 GET /getVoterBonus/producer000/true
hit pv1 GET /getProducerVoteInfo/producer000/true
hit pv2 GET /getProducerVoteInfo/%00/true
hit ram GET /getRAMInfo
hit gas GET /getGasRatio
hit node GET /getNodeInfo
hit exectx POST /execTx '{}'
hit sendtx POST /sendTx '{}'
hit lcs1 POST /listContractStorage '{"id":"auth.iost","key":"auth","limit":-1}'
hit lcs2 POST /listContractStorage '{"id":"auth.iost","key":"auth","limit":1000000000,"offset":-1}'
hit lcs3 POST /listContractStorage '{}'
hit lcs4 POST /listContractStorage '{"id":"auth.iost","key":"auth","limit":9223372036854775807}'
echo "===== FINAL alive=$(alive) head=$(head_blk) ====="
kill "$(pid)" 2>/dev/null || true
echo "===== ZZGW2 DONE ====="
