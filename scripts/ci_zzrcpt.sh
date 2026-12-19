#!/usr/bin/env bash
# zzrcpt: V8 host bridge drops Cost.Net -> blockchain.receipt is charged 0 gas per byte.
# receipt cost = ReceiptCost(len) = NewCost(0, 1, 0)*len (vm/host/costs.go:30, ReceiptPrice Net=1).
# goReceipt returns only cost.CPU (vm/v8vm/blockchain.go:150), CPU is 0 -> gasUsed 0.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwR --expiration 90)
rm -rf /tmp/iwR; mkdir -p /tmp/iwR
sep() { echo; echo "===== $* ====="; }

cat > /tmp/rcpt.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageR
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pR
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
    path: logsR
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageR p2pR logsR; mkdir -p storageR p2pR logsR
(./bin/iserver -f /tmp/rcpt.yml > nodeR.log 2>&1 & echo $! > /tmp/nodeR.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 200 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 200000 --account admin 2>&1 | tail -1
sleep 3

sep "publish RcptProbe"
OUT=$("${IW[@]}" publish scripts/rcptprobe.js scripts/rcptprobe.js.abi --account admin 2>&1)
echo "$OUT" | tail -4
CON=$(echo "$OUT" | grep -o 'Contract[1-9A-HJ-NP-Za-km-z]\{20,\}' | tail -1)
echo "CON=$CON"
sleep 3

callone() { # size count
  local size=$1 count=$2
  local out h rc
  out=$(timeout 300 "${IW[@]}" call "$CON" rec "[$size,$count]" --account admin --gas_limit 4000000 2>&1)
  h=$(echo "$out" | grep -oE 'The transaction hash is: [A-Za-z0-9]+' | awk '{print $NF}')
  echo "--- rec size=$size count=$count hash=$h"
  echo "$out" | grep -aE "statusCode|message|ERROR|SUCCESS" | head -4
  if [ -n "${h:-}" ]; then
    sleep 3
    local r=$(curl -s -m 15 "http://127.0.0.1:30001/getTxReceiptByTxHash/$h")
    echo "RAW400: ${r:0:400}"
    echo "$r" | python3 -c "
import sys,json
try:
    d=json.load(sys.stdin)
    print('KEYS', sorted(d.keys()))
    print('GAS', d.get('gas_usage'))
    rc=d.get('receipts',[]) or []
    print('rcpts', len(rc), [len(x.get('content','')) for x in rc][:3])
except Exception as e:
    print('parse err', e)
"
    "${IW[@]}" receipt "$h" 2>&1 | grep -aE "gas_usage|status_code|content" | head -6
  fi
}

sep "baseline: 10-byte receipt x1"
callone 10 1
sep "100 bytes x1"
callone 100 1
sep "1000 bytes x1"
callone 1000 1
sep "10000 bytes x1"
callone 10000 1
sep "100000 bytes x1"
callone 100000 1
sep "1000 bytes x10"
callone 1000 10
sep "1000 bytes x100"
callone 1000 100
sep "9000 bytes x100"
callone 9000 100
sep "1000 bytes x1000"
callone 1000 1000

sep "node alive? $(kill -0 $(cat /tmp/nodeR.pid) 2>/dev/null && echo yes || echo no)"
kill $(cat /tmp/nodeR.pid) 2>/dev/null || true
echo "===== ZZRCPT DONE ====="
