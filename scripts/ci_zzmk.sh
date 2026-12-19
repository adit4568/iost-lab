#!/usr/bin/env bash
# zzmk: gas/wall-time of storage mapKeys / globalMapKeys vs map size
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwMK --expiration 90)
rm -rf /tmp/iwMK; mkdir -p /tmp/iwMK
PIDF=/tmp/nodeMK.pid
sep() { echo; echo "===== $* ====="; }
pid() { cat "$PIDF" 2>/dev/null; }
head_blk() { curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin).get('head_block'))" 2>/dev/null; }

cat > /tmp/mk.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageMK
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pMK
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
    path: logsMK
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageMK p2pMK logsMK; mkdir -p storageMK p2pMK logsMK
(./bin/iserver -f /tmp/mk.yml > nodeMK.log 2>&1 & echo $! > "$PIDF")
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 200 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 2000000 --account admin 2>&1 | tail -1
sleep 3

sep "publish MkProbe"
OUT=$("${IW[@]}" publish scripts/zzmk.js scripts/zzmk.js.abi --account admin 2>&1)
echo "$OUT" | tail -4
CON=$(echo "$OUT" | grep -o 'Contract[1-9A-HJ-NP-Za-km-z]\{20,\}' | tail -1)
echo "CON=$CON"
sleep 3

callone() {
  local fn=$1 args=$2 gl=$3
  local out h t0 t1 ms hb0 hb1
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

sep "loop 2000 (baseline)"
callone loop "[2000]" 4000000
sep "fill 2000 small keys"
callone fill "[2000]" 4000000
sep "mk (mapKeys own map, JSON.parse wrapper)"
callone mk "[]" 4000000
sep "gmkc (globalMapKeys own map)"
callone gmkc "[]" 4000000
sep "gmkl (globalMapLen)"
callone gmkl "[]" 4000000
sep "fill more 8000 (total 10000)"
callone fill "[8000]" 4000000
sep "mk 10000"
callone mk "[]" 4000000
sep "gmkc 10000"
callone gmkc "[]" 4000000

sep "FINAL alive=$(kill -0 "$(pid)" 2>/dev/null && echo yes || echo no) head=$(head_blk)"
kill "$(pid)" 2>/dev/null || true
echo "===== ZZMK DONE ====="
