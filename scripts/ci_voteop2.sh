#!/usr/bin/env bash
# zzvoteop2: escalation of F15. After attacker-owned account "operator" logs out the
# only witness (producer000), wait for the next vote epoch (block 1200) and observe
# what vote_producer.iost/stat does to pendingProducerList and whether the chain keeps
# producing blocks.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwaVO2 --expiration 90)
rm -rf /tmp/iwaVO2; mkdir -p /tmp/iwaVO2
sep() { echo; echo "===== $* ====="; }
store() { curl -s -m 5 -X POST 127.0.0.1:30001/getContractStorage -d "{\"id\":\"vote_producer.iost\",\"key\":\"$1\",\"field\":\"\",\"by_longest_chain\":true}"; echo; }
headnum() { curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | python3 -c "import sys,json
try: print(json.load(sys.stdin).get('head_block',''))
except Exception: print('ERR')" 2>/dev/null; }

cat > /tmp/vo2.yml <<YML
acc:
  id: producer000
  seckey: "1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageVO2
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pVO2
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
    path: logsVO2
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageVO2 p2pVO2 logsVO2; mkdir -p storageVO2 p2pVO2 logsVO2
./bin/iserver -f /tmp/vo2.yml > nodeVO2.log 2>&1 &
echo $! > /tmp/nodeVO2.pid
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 100000 --account admin 2>&1 | tail -1
timeout 120 "${IW[@]}" account create operator --account admin --initial_balance 50 --initial_gas_pledge 60 --initial_ram 20000 2>&1 | tail -1
sleep 2
sep "pendingProducerList BEFORE"
store pendingProducerList
sep "logOutProducer(producer000) as operator"
timeout 120 "${IW[@]}" call vote_producer.iost logOutProducer '["producer000"]' --account operator 2>&1 | grep -aE "statusCode|message" | head -3
sep "pendingProducerList AFTER logOut"
store pendingProducerList
sep "waiting for block 1200 (0.5s/block)"
for i in $(seq 1 40); do
  h=$(headnum)
  echo "t=$((i*20))s head=$h pending=$(store pendingProducerList | head -c 120)"
  case "$h" in
    12[0-9][0-9]|1[3-9][0-9][0-9]) break;;
  esac
  sleep 20
done
sep "pendingProducerList at/after epoch"
store pendingProducerList
sep "currentProducerList at/after epoch"
store currentProducerList
sep "recent blocks"
grep -a 'Generate block' nodeVO2.log | tail -3 | cut -c1-170
sep "stat / panic / fatal lines"
grep -a -E 'panic|fatal|Fatal|ERROR.*stat|invalid vote_producer|empty' nodeVO2.log | tail -10 | cut -c1-200
sep "last log lines"
tail -5 nodeVO2.log | cut -c1-200
sep "node alive? $(kill -0 $(cat /tmp/nodeVO2.pid) 2>/dev/null && echo yes || echo no)"
kill $(cat /tmp/nodeVO2.pid) 2>/dev/null || true
echo "===== ZZVOTEOP2 DONE ====="
