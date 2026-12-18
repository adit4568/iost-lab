#!/usr/bin/env bash
# Deep round: multi-node race detector run.
# node A = producer000 (witness, generates blocks), node B = ordinary peer that
# syncs from A (full block/tx/receipt verification path). Both built with -race.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet --chain_id 1020 --account_dir /tmp/iwr --expiration 90)
rm -rf /tmp/iwr; mkdir -p /tmp/iwr
sep() { echo; echo "===== $* ====="; }

cat > /tmp/raceA.yml <<YML
acc:
  id: producer000
  seckey: "1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageRA
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pRA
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
    path: logsRA
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageRA p2pRA logsRA; mkdir -p storageRA p2pRA logsRA
(./bin/iserver-race -f /tmp/raceA.yml > nodeRA.log 2>&1 & echo $! > /tmp/nodeRA.pid)
for _ in $(seq 1 90); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 8
sep "A up: node info"
curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | head -c 600; echo
PEER=$(curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | jq -r '.network.id')
echo "peer id: $PEER"
if [ -z "$PEER" ] || [ "$PEER" = "null" ]; then echo "NO PEER ID"; tail -20 nodeRA.log; exit 1; fi

# fresh ed25519 key for node B
./bin/iwallet key --sign_algo ed25519 > /tmp/keyB.json 2>/dev/null || true
KEYB=$(jq -r '.Seckey // empty' /tmp/keyB.json 2>/dev/null)
if [ -z "$KEYB" ]; then cat /tmp/keyB.json; KEYB="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"; fi
echo "keyB=${KEYB:0:10}..."

cat > /tmp/raceB.yml <<YML
acc:
  id: peerB
  seckey: "$KEYB"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageRB
p2p:
  listenaddr: 127.0.0.1:30010
  seednodes:
    - "/ip4/127.0.0.1/tcp/30000/ipfs/$PEER"
  chainid: 1020
  version: 1
  datapath: p2pRB
  inboundConn: 20
  outboundConn: 10
  adminPort: 30015
rpc:
  enable: true
  gatewayaddr: 127.0.0.1:30011
  grpcaddr: 127.0.0.1:30012
  trytx: false
  exectx: false
  allowOrigins:
    - "*"
debug:
  listenaddr: 127.0.0.1:30013
log:
  filelog:
    path: logsRB
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageRB p2pRB logsRB; mkdir -p storageRB p2pRB logsRB
(./bin/iserver-race -f /tmp/raceB.yml > nodeRB.log 2>&1 & echo $! > /tmp/nodeRB.pid)
for _ in $(seq 1 90); do curl -s -m 2 -X POST 127.0.0.1:30011/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 10
sep "B info (peer count expected > 0)"
for _ in $(seq 1 20); do
  PC=$(curl -s -m 5 -X POST 127.0.0.1:30011/getNodeInfo -d '{}' | jq -r '.network.peer_count' 2>/dev/null)
  if [ "${PC:-0}" -gt 0 ] 2>/dev/null; then break; fi
  sleep 3
done
curl -s -m 5 -X POST 127.0.0.1:30011/getNodeInfo -d '{}' | jq -c '{id:.network.id, peers:.network.peer_count}' 2>/dev/null
echo "A head: $(curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | jq -r '.head_block')"
echo "B head: $(curl -s -m 5 -X POST 127.0.0.1:30011/getChainInfo -d '{}' | jq -r '.head_block')"

sep "fund admin + plain000 on A"
"${IW[@]}" -s 127.0.0.1:30002 account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" -s 127.0.0.1:30002 sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" -s 127.0.0.1:30002 sys ram-buy 100000 --account admin 2>&1 | tail -1
timeout 120 "${IW[@]}" -s 127.0.0.1:30002 account create plain000 --account admin --initial_balance 100 --initial_gas_pledge 60 --initial_ram 20000 2>&1 | tail -2

sep "concurrent load: RPC on both nodes + txs from A + peer sync"
load_rpc() {
  local port="$1"
  for i in $(seq 1 40); do
    for m in 'getChainInfo:{}' 'getNodeInfo:{}' 'getRAMInfo:{}' 'getBlockByNumber:{"number":1,"complete":true}' "getAccount:{\"name\":\"admin\"}" 'getContractStorage:{"id":"vote_producer.iost","key":"currentProducerList"}'; do
      local ep="${m%%:*}"; local body="${m#*:}"
      curl -s -m 5 -X POST "127.0.0.1:$port/$ep" -d "$body" > /dev/null
    done
  done
}
for w in 1 2 3; do load_rpc 30001 & done
for w in 1 2 3; do load_rpc 30011 & done
for t in 1 2 3 4 5; do
  ( "${IW[@]}" -s 127.0.0.1:30002 transfer plain000 0.01 --account admin > /tmp/txr_$t.log 2>&1 ) &
done
wait
sep "load done; node states"
echo "A pid $(cat /tmp/nodeRA.pid) $(kill -0 $(cat /tmp/nodeRA.pid) 2>/dev/null && echo alive || echo dead)"
echo "B pid $(cat /tmp/nodeRB.pid) $(kill -0 $(cat /tmp/nodeRB.pid) 2>/dev/null && echo alive || echo dead)"
sep "B chain height (sync from A)"
curl -s -m 5 -X POST 127.0.0.1:30011/getChainInfo -d '{}' | jq -c '.head_block' 2>/dev/null | head -c 300; echo

sep "DATA RACE lines A"
grep -c "DATA RACE" nodeRA.log 2>/dev/null || true
grep -m 6 -A 12 "DATA RACE" nodeRA.log 2>/dev/null | head -60
sep "DATA RACE lines B"
grep -c "DATA RACE" nodeRB.log 2>/dev/null || true
grep -m 6 -A 12 "DATA RACE" nodeRB.log 2>/dev/null | head -60
sep "panic lines"
grep -aiE "^panic:|unexpected fault|SIGSEGV" nodeRA.log nodeRB.log | head -10

kill $(cat /tmp/nodeRA.pid) $(cat /tmp/nodeRB.pid) 2>/dev/null || true
sleep 2
echo "===== RACE RUN DONE ====="
