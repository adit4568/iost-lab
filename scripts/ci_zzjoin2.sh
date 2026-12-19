#!/usr/bin/env bash
# zzstr: V8 String.prototype.repeat allocates BEFORE charging gas; MemUsageCheck only every 10th incr.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwS --expiration 90)
rm -rf /tmp/iwS; mkdir -p /tmp/iwS
PIDF=/tmp/nodeS.pid
sep() { echo; echo "===== $* ====="; }
pid() { cat "$PIDF" 2>/dev/null; }
rss() { awk '/VmRSS/{printf "%.0f MB", $2/1024}' /proc/"$(pid)"/status 2>/dev/null || echo NA; }
hwm() { awk '/VmHWM/{printf "%.0f MB", $2/1024}' /proc/"$(pid)"/status 2>/dev/null || echo NA; }

cat > /tmp/str.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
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
(./bin/iserver -f /tmp/str.yml > nodeS.log 2>&1 & echo $! > "$PIDF")
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
echo "BOOT RSS: $(rss)  HWM: $(hwm)"
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 200 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 200000 --account admin 2>&1 | tail -1
sleep 3

sep "publish JoinProbe2"
OUT=$("${IW[@]}" publish scripts/zzjoin2.js scripts/zzjoin2.js.abi --account admin 2>&1)
echo "$OUT" | tail -4
CON=$(echo "$OUT" | grep -o 'Contract[1-9A-HJ-NP-Za-km-z]\{20,\}' | tail -1)
echo "CON=$CON"
sleep 3

callone() { # name args gaslimit
  local name=$1 args=$2 gl=$3
  local out h rc
  echo "--- RSS before: $(rss)  HWM: $(hwm)"
  out=$(timeout 300 "${IW[@]}" call "$CON" "$name" "$args" --account admin --gas_limit "$gl" 2>&1)
  h=$(echo "$out" | grep -oE 'The transaction hash is: [A-Za-z0-9]+' | awk '{print $NF}')
  echo "--- $name $args gl=$gl hash=$h"
  echo "$out" | grep -aE "statusCode|message|ERROR|SUCCESS" | head -4
  if [ -n "${h:-}" ]; then
    sleep 4
    rc=$(curl -s -m 20 "http://127.0.0.1:30001/getTxReceiptByTxHash/$h")
    echo "RECEIPT: ${rc:0:300}"
    echo "$rc" | python3 -c "
import sys,json
try:
    d=json.load(sys.stdin)
    print('GAS', d.get('gas_usage'), 'STATUS', d.get('status_code'), 'MSG', (d.get('message') or '')[:120])
except Exception as e:
    print('parse err', e)
"
  fi
  sleep 2
  echo "--- alive: $(kill -0 "$(pid)" 2>/dev/null && echo yes || echo no)  RSS after: $(rss)  HWM: $(hwm)"
}

callone() { # args gaslimit
  local args=$1 gl=$2
  local out h rc
  echo "--- RSS before: $(rss)  HWM: $(hwm)"
  out=$(timeout 300 "${IW[@]}" call "$CON" jbk "$args" --account admin --gas_limit "$gl" 2>&1)
  h=$(echo "$out" | grep -oE 'The transaction hash is: [A-Za-z0-9]+' | awk '{print $NF}')
  echo "--- jbk $args gl=$gl hash=$h"
  echo "$out" | grep -aE "statusCode|message|ERROR|SUCCESS" | head -4
  if [ -n "${h:-}" ]; then
    sleep 4
    rc=$(curl -s -m 20 "http://127.0.0.1:30001/getTxReceiptByTxHash/$h")
    echo "$rc" | python3 -c "
import sys,json
try:
    d=json.load(sys.stdin)
    print('GAS', d.get('gas_usage'), 'STATUS', d.get('status_code'), 'MSG', (d.get('message') or '')[:150], 'RET', (d.get('returns') or [''])[0][:60])
except Exception as e:
    print('parse err', e)
"
  fi
  sleep 2
  echo "--- alive: $(kill -0 "$(pid)" 2>/dev/null && echo yes || echo no)  RSS $(rss)  HWM $(hwm)"
}

sep "control jbk small"
callone "[10,5,1]" 4000000
sep "jbk(6688,80272,1) one ~536MB string"
callone "[6688,80272,1]" 4000000
sep "jbk(6688,80272,3) ~1.6GB live"
callone "[6688,80272,3]" 4000000
sep "jbk(6688,80272,6) ~3.2GB live"
callone "[6688,80272,6]" 4000000
sep "jbk(6688,80272,12) ~6.4GB live"
callone "[6688,80272,12]" 4000000

sep "FINAL alive=$(kill -0 "$(pid)" 2>/dev/null && echo yes || echo no) RSS $(rss) HWM $(hwm)"
tail -25 nodeS.log | cut -c1-200 || true
kill "$(pid)" 2>/dev/null || true
echo "===== ZZJOIN2 DONE ====="
