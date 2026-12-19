#!/usr/bin/env bash
# zzcv: IOSTCrypto.verify charges only msg length; sig/pubkey base58 decode is O(n^2)
# and runs inside a Go C call, so V8 TerminateExecution cannot interrupt it.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwD --expiration 90)
rm -rf /tmp/iwD; mkdir -p /tmp/iwD
PIDF=/tmp/nodeD.pid
sep() { echo; echo "===== $* ====="; }
pid() { cat "$PIDF" 2>/dev/null; }
head_blk() { curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin).get('head_block'))" 2>/dev/null; }

cat > /tmp/cv2.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageD
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pD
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
    path: logsD
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageD p2pD logsD; mkdir -p storageD p2pD logsD
(./bin/iserver -f /tmp/cv2.yml > nodeD.log 2>&1 & echo $! > "$PIDF")
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 200 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 200000 --account admin 2>&1 | tail -1
sleep 3

sep "publish CvProbe2"
OUT=$("${IW[@]}" publish scripts/zzcv2.js scripts/zzcv2.js.abi --account admin 2>&1)
echo "$OUT" | tail -4
CON=$(echo "$OUT" | grep -o 'Contract[1-9A-HJ-NP-Za-km-z]\{20,\}' | tail -1)
echo "CON=$CON"
sleep 3

callone() { # fn args gaslimit
  local fn=$1 args=$2 gl=$3
  local out h rc t0 t1 ms hb0 hb1
  hb0=$(head_blk)
  t0=$(date +%s%N)
  out=$(timeout 600 "${IW[@]}" call "$CON" "$fn" "$args" --account admin --gas_limit "$gl" 2>&1)
  t1=$(date +%s%N)
  ms=$(( (t1 - t0) / 1000000 ))
  h=$(echo "$out" | grep -oE 'The transaction hash is: [A-Za-z0-9]+' | awk '{print $NF}')
  echo "--- $fn $args gl=$gl hash=$h iwallet_wait_ms=$ms head_before=$hb0"
  echo "$out" | grep -aE "statusCode|message|ERROR|SUCCESS" | head -4
  if [ -n "${h:-}" ]; then
    sleep 3
    rc=$(curl -s -m 30 "http://127.0.0.1:30001/getTxReceiptByTxHash/$h")
    echo "$rc" | python3 -c "
import sys,json
try:
    d=json.load(sys.stdin)
    print('GAS', d.get('gas_usage'), 'STATUS', d.get('status_code'), 'MSG', (d.get('message') or '')[:200], 'RET', (d.get('returns') or [''])[0][:60])
except Exception as e:
    print('parse err', e)
"
  fi
  hb1=$(head_blk)
  echo "--- head_after=$hb1 alive=$(kill -0 "$(pid)" 2>/dev/null && echo yes || echo no)"
  sleep 2
}

sep "base 16 (control repeat)"
callone base "[16]" 4000000
sep "vf 16 (control verify)"
callone vf "[16]" 4000000
sep "base 65536 (repeat only, max input length)"
callone base "[65536]" 4000000
sep "vf 65536 (one verify, sig at INPUT_MAX_LENGTH)"
callone vf "[65536]" 4000000
sep "vfl 16 1000 (control loop of 1000 small verifies)"
callone vfl "[16,1000]" 4000000
sep "vfl 65536 20 (loop big sig, expect execution killed at ~200ms)"
callone vfl "[65536,20]" 4000000
sep "vpl 65536 20 (loop big pubkey)"
callone vpl "[65536,20]" 4000000

sep "FINAL alive=$(kill -0 "$(pid)" 2>/dev/null && echo yes || echo no) head=$(head_blk)"
tail -25 nodeD.log | cut -c1-200 || true
kill "$(pid)" 2>/dev/null || true
echo "===== ZZCV2 DONE ====="
