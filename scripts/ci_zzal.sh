#!/usr/bin/env bash
# zzal: system.iost/setCode with Info.abi amountLimit=[null]
# checkAmountLimitValid -> CheckAmountLimit derefs limit.Token on nil *Amount
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwa2 --expiration 90)
rm -rf /tmp/iwa2; mkdir -p /tmp/iwa2
sep() { echo; echo "===== $* ====="; }
alive() { kill -0 "$(cat /tmp/nodeAL.pid)" 2>/dev/null && echo alive || echo dead; }

cat > /tmp/zal.yml <<YML
acc:
  id: producer000
  seckey: "1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageAL
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pAL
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
    path: logsAL
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageAL p2pAL logsAL; mkdir -p storageAL p2pAL logsAL
./bin/iserver -f /tmp/zal.yml > nodeAL.log 2>&1 &
echo $! > /tmp/nodeAL.pid
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 100000 --account admin 2>&1 | tail -1
timeout 120 "${IW[@]}" account create plain000 --account admin --initial_balance 100 --initial_gas_pledge 60 --initial_ram 20000 2>&1 | tail -1
sleep 2

printf 'x' > /tmp/al.js
printf '%s' '{"lang":"native","version":"1.0.0","abi":[{"name":"f","args":[],"amountLimit":[null]}]}' > /tmp/al.abi
sep "publish al with amountLimit [null]"
OUT=$(timeout 120 "${IW[@]}" publish /tmp/al.js /tmp/al.abi --account plain000 2>&1)
echo "$OUT" | tail -5
sleep 4
sep "node $(alive)"
grep -a -m1 -A 12 "panic:" nodeAL.log | head -18
echo "--- fatal?"; grep -a -m2 "checkAmountLimitValid\|CheckAmountLimit" nodeAL.log | head -4
kill $(cat /tmp/nodeAL.pid) 2>/dev/null || true
echo "===== ZAL DONE ====="
