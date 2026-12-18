#!/usr/bin/env bash
# zzgas: gas.iost/pledge with amount whose pledge*GasLimit overflows int64
# pledge(): limitDelta := pledgeAmountF.Mul(GasLimit) -> nil; gasDelta ok;
# t==0 branch -> SetGasPledgeTotal(name, totalDelta) -> putFixed sees value.Err != nil -> ilog.Fatalf -> os.Exit(1)
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwg --expiration 90)
rm -rf /tmp/iwg; mkdir -p /tmp/iwg
sep() { echo; echo "===== $* ====="; }
alive() { kill -0 "$(cat /tmp/nodeGAS.pid)" 2>/dev/null && echo alive || echo dead; }

cat > /tmp/gas.yml <<YML
acc:
  id: producer000
  seckey: "1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageGAS
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pGAS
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
    path: logsGAS
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageGAS p2pGAS logsGAS; mkdir -p storageGAS p2pGAS logsGAS
./bin/iserver -f /tmp/gas.yml > nodeGAS.log 2>&1 &
echo $! > /tmp/nodeGAS.pid
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
sep "import admin"
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
sep "admin balance before"
curl -s -m 5 -X POST 127.0.0.1:30001/getTokenBalance -H 'content-type: application/json' -d '{"account":"admin","token":"iost"}' | head -c 400; echo
sep "admin gas update time check (getAccount)"
curl -s -m 5 -X POST 127.0.0.1:30001/getAccount -H 'content-type: application/json' -d '{"name":"admin"}' | grep -o '"gas_info":{[^}]*}' | head -c 400; echo
sep "pledge 500000.12345678 from admin (fresh gas user admin)"
OUT=$(timeout 60 "${IW[@]}" sys gas-pledge 500000.12345678 --account admin 2>&1)
RC=$?
echo "rc=$RC"
echo "$OUT" | tail -12
sleep 5
sep "node status / log"
alive
echo "--- fatal/panic lines"
grep -a -n "panic:\|Fatal\|GasHandler putFixed\|should not reach" nodeGAS.log | head -10
echo "--- tail"
tail -30 nodeGAS.log
echo "--- nodeGAS.log size: $(wc -c < nodeGAS.log)"
kill $(cat /tmp/nodeGAS.pid) 2>/dev/null || true
sleep 2
echo "===== ZZGAS DONE ====="
