#!/usr/bin/env bash
# zzst: minimal repro — Number.prototype.toLocaleString inside a contract -> V8 Fatal (ICU data missing) -> node dies
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwST --expiration 90)
rm -rf /tmp/iwST; mkdir -p /tmp/iwST
PIDF=/tmp/nodeST.pid
sep() { echo; echo "===== $* ====="; }
pid() { cat "$PIDF" 2>/dev/null; }
alive() { kill -0 "$(pid)" 2>/dev/null && echo yes || echo no; }

cat > /tmp/st.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageST
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pST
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
    path: logsST
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageST p2pST logsST; mkdir -p storageST p2pST logsST
(./bin/iserver -f /tmp/st.yml > nodeST.log 2>&1 & echo $! > "$PIDF")
for _ in $(seq 1 60); do
  curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2
done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 200 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 200000 --account admin 2>&1 | tail -1
sleep 3

sep "publish StProbe"
OUT=$("${IW[@]}" publish scripts/zzst.js scripts/zzst.js.abi --account admin 2>&1)
echo "$OUT" | tail -4
CON=$(echo "$OUT" | grep -o 'Contract[1-9A-HJ-NP-Za-km-z]\{20,\}' | tail -1)
echo "CON=$CON"
sleep 3

callone() {
  local fn=$1 args=$2 gl=$3
  local out h t0 t1 ms
  t0=$(date +%s%N)
  out=$(timeout 120 "${IW[@]}" call "$CON" "$fn" "$args" --account admin --gas_limit "$gl" 2>&1)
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

sep "rt roundtrip"
callone rt "[]" 4000000
sep "mp map fields"
callone mp "[]" 4000000
sep "badkey (expect error, node alive)"
callone badkey "[]" 4000000
sep "bigkey 65 (expect error, node alive)"
callone bigkey "[]" 4000000
sep "badmapkey (expect error, node alive)"
callone badmapkey "[]" 4000000
sep "FINAL alive=$(alive)"
tail -20 nodeST.log | cut -c1-220 || true
kill "$(pid)" 2>/dev/null || true
echo "===== ZZST DONE ====="
