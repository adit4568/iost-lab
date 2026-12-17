#!/usr/bin/env bash
# ListContractStorage: missing lower bound on `limit` (negative -> unlimited scan)
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw
sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null; }
alive() { kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo dead; }

cat > /tmp/st.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
  maxTxLimitTime: 200
db:
  ldbpath: storageS
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pS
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
    path: logsS
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageS p2pS logsS; mkdir -p storageS p2pS logsS
(./bin/iserver -f /tmp/st.yml > nodeS.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1

sep "gas + ram for admin"
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -3
"${IW[@]}" sys ram-buy 400000 --account admin 2>&1 | tail -3

sep "publish Fill contract"
OUT=$("${IW[@]}" publish scripts/fill.js scripts/fill.js.abi --account admin 2>&1)
echo "$OUT" | tail -5
CON=$(echo "$OUT" | grep -o 'Contract[1-9A-HJ-NP-Za-km-z]\{20,\}' | tail -1)
echo "CON=$CON"
sleep 3

sep "fillMap 600 entries (payer=admin), 200 per call"
for r in 1 2 3; do
  timeout 90 "${IW[@]}" call "$CON" fillMap '["m", 200, "admin"]' --account admin 2>&1 | grep -aE "statusCode|message|SUCCESS|ERROR|returns" | head -4
  sleep 1
done
sep "fillKV 300 entries"
for r in 1 2 3; do
  timeout 90 "${IW[@]}" call "$CON" fillKV '[100, "admin"]' --account admin 2>&1 | grep -aE "statusCode|message|SUCCESS|ERROR|returns" | head -4
  sleep 1
done

q() { # limit label
  local lim="$1"
  local body="{\"id\":\"$CON\",\"limit\":$lim,\"storageType\":1}"
  local t0=$(date +%s%N)
  local out
  out=$(curl -s -m 60 -X POST 127.0.0.1:30001/listContractStorage -d "$body")
  local t1=$(date +%s%N)
  echo "limit=$lim bytes=${#out} ms=$(( (t1-t0)/1000000 )) count=$(echo "$out" | jq -r '.datas|length' 2>/dev/null) err=$(echo "$out" | grep -o '"message":"[^"]*"' | head -1)"
}

sep "rss before queries $(rss) kB   node=$(alive)"
sep "storageType=MAP"
q 100
q 1000
q 0
q -1
q -9223372036854775808
sep "rss after queries $(rss) kB   node=$(alive)"

sep "storageType=KV (prefix k)"
KVQ=$(curl -s -m 60 -X POST 127.0.0.1:30001/listContractStorage -d "{\"id\":\"$CON\",\"limit\":-1,\"storageType\":0}")
echo "KV limit=-1 bytes=${#KVQ} count=$(echo "$KVQ" | jq -r '.datas|length' 2>/dev/null)"
sep "GetContractStorageFields on map key m (no limit)"
F=$(curl -s -m 60 -X POST 127.0.0.1:30001/getContractStorageFields -d "{\"id\":\"$CON\",\"key\":\"m\"}")
echo "fields bytes=${#F} count=$(echo "$F" | jq -r '.fields|length' 2>/dev/null) head=$(echo "$F" | head -c 200)"

sep "final: node=$(alive) rss=$(rss) kB  height=$(curl -s -m 4 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | grep -o '\"head_block\":\"[0-9]*\"' | head -1)"
tail -5 nodeS.log
