#!/usr/bin/env bash
# zznat: dynamic malformed-argument matrix across native + genesis JS contract ABIs
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwNAT --expiration 90)
rm -rf /tmp/iwNAT; mkdir -p /tmp/iwNAT
PIDF=/tmp/nodeNAT.pid
pid() { cat "$PIDF" 2>/dev/null; }
alive() { kill -0 "$(pid)" 2>/dev/null && echo yes || echo no; }
sep() { echo; echo "===== $* ====="; }
headblk() { curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin).get('head_block'))" 2>/dev/null; }

cat > /tmp/nat.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageNAT
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pNAT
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
    path: logsNAT
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageNAT p2pNAT logsNAT; mkdir -p storageNAT p2pNAT logsNAT
(./bin/iserver -f /tmp/nat.yml > nodeNAT.log 2>&1 & echo $! > "$PIDF")
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 200 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 200000 --account admin 2>&1 | tail -1
sleep 3
sep "start matrix head=$(headblk) alive=$(alive)"

n=0; suc=0; bad=0; dead_at=""
while IFS='|' read -r con act mode args; do
  [ -z "$con" ] && continue
  n=$((n+1))
  out=$(timeout 90 "${IW[@]}" call "$con" "$act" "$args" --account admin --gas_limit 200000 2>&1)
  if echo "$out" | grep -q '"statusCode": "SUCCESS"'; then suc=$((suc+1)); st=SUCCESS;
  elif echo "$out" | grep -q '"statusCode"'; then st=$(echo "$out" | grep -o '"statusCode": "[A-Z_]*"' | head -1 | cut -d'"' -f4); bad=$((bad+1));
  else st=ERR_; bad=$((bad+1)); fi
  msg=$(echo "$out" | grep -oE '"message": "[^"]{0,120}' | head -1)
  echo "N$n $con/$act $mode -> $st $msg"
  if [ "$(alive)" != "yes" ]; then dead_at="$con|$act|$mode|$args"; echo "DEAD_AT $dead_at"; break; fi
done < scripts/zznat_cases.txt

sep "FINAL cases=$n success=$suc other=$bad alive=$(alive) dead_at=${dead_at:-none} head=$(headblk)"
if [ -n "$dead_at" ]; then echo "--- node tail"; tail -40 nodeNAT.log | cut -c1-240; fi
kill "$(pid)" 2>/dev/null || true
echo "===== ZZNAT DONE ====="
