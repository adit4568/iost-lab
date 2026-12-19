#!/usr/bin/env bash
# zzv8: V8 heavy builtins (regex backtracking, deep JSON.parse, sort, concat) gas vs wall time
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwV8 --expiration 90)
rm -rf /tmp/iwV8; mkdir -p /tmp/iwV8
PIDF=/tmp/nodeV8.pid
sep() { echo; echo "===== $* ====="; }
pid() { cat "$PIDF" 2>/dev/null; }
alive() { kill -0 "$(pid)" 2>/dev/null && echo yes || echo no; }

cat > /tmp/v8.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageV8
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pV8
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
    path: logsV8
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageV8 p2pV8 logsV8; mkdir -p storageV8 p2pV8 logsV8
(./bin/iserver -f /tmp/v8.yml > nodeV8.log 2>&1 & echo $! > "$PIDF")
for _ in $(seq 1 60); do
  curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2
done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 200 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 200000 --account admin 2>&1 | tail -1
sleep 3

sep "publish V8Probe"
OUT=$("${IW[@]}" publish scripts/zzv8.js scripts/zzv8.js.abi --account admin 2>&1)
echo "$OUT" | tail -4
CON=$(echo "$OUT" | grep -o 'Contract[1-9A-HJ-NP-Za-km-z]\{20,\}' | tail -1)
echo "CON=$CON"
sleep 3

callone() {
  local fn=$1 args=$2 gl=$3
  local out h t0 t1 ms
  t0=$(date +%s%N)
  out=$(timeout 620 "${IW[@]}" call "$CON" "$fn" "$args" --account admin --gas_limit "$gl" 2>&1)
  t1=$(date +%s%N)
  ms=$(( (t1 - t0) / 1000000 ))
  h=$(echo "$out" | grep -oE 'The transaction hash is: [A-Za-z0-9]+' | awk '{print $NF}')
  echo "--- $fn $args gl=$gl hash=${h:-none} iwallet_wait_ms=$ms"
  echo "$out" | grep -aE "statusCode|message|ERROR|SUCCESS" | head -4
  if [ -n "${h:-}" ]; then
    sleep 3
    rc=$(curl -s -m 30 "http://127.0.0.1:30001/getTxReceiptByTxHash/$h")
    echo "$rc" | python3 -c "
import sys,json
try:
    d=json.load(sys.stdin)
    print('GAS', d.get('gas_usage'), 'STATUS', d.get('status_code'), 'MSG', (d.get('message') or '')[:200], 'RET', (d.get('returns') or [''])[0][:80])
except Exception as e:
    print('parse err', e)
"
  fi
  echo "--- alive=$(alive)"
  sleep 2
}

sep "baseline rc 1000"
callone rc "[1000]" 4000000
sep "rc 100000"
callone rc "[100000]" 4000000
sep "so 10000"
callone so "[10000]" 4000000
sep "jp 1000 (nested 1000)"
callone jp "[1000]" 4000000
sep "rx 15 (backtrack small)"
callone rx "[15]" 4000000
sep "rx 20"
callone rx "[20]" 4000000
sep "rx 25"
callone rx "[25]" 4000000
sep "rx 30"
callone rx "[30]" 4000000

sep "FINAL alive=$(alive)"
tail -20 nodeV8.log | cut -c1-220 || true
kill "$(pid)" 2>/dev/null || true
echo "===== ZZV8 DONE ====="
