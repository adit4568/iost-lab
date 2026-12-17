#!/usr/bin/env bash
# Two-witness chain halt: fresh account creates token721 symbol, then submits negative-index tx.
# Both witnesses hold the tx in their pool; each dies when it tries to produce the block.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2/1024" MB"}' /proc/"$(cat $1)"/status 2>/dev/null || echo dead; }
alive() { kill -0 "$(cat $1)" 2>/dev/null && echo alive || echo dead; }
head_of() { curl -s -m 3 -X POST "127.0.0.1:$1/getChainInfo" -d '{}' | python3 -c "import sys,json;d=json.load(sys.stdin);print('head',d.get('head_block'),'lib',d.get('lib_block'))" 2>/dev/null || echo down; }
wait_rpc() { for _ in $(seq 1 60); do curl -s -m 2 -X POST "127.0.0.1:$1/getChainInfo" -d '{}' | grep -q head_block && return 0; sleep 2; done; return 1; }

mkcfg() { # file accid seckey p2p gw grpc debug datapath ldb logs seed
cat > "$1" <<YML
acc:
  id: $2
  seckey: $3
  algorithm: ed25519
genesis: config/genesis2
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
  maxTxLimitTime: 200
db:
  ldbpath: ${9}
snapshot:
  enable: false
  filepath: ${9}/snapshot.tar.gz
p2p:
  listenaddr: 127.0.0.1:$4
  seednodes: [${11}]
  chainid: 1020
  version: 1
  datapath: ${8}
  inboundConn: 20
  outboundConn: 10
  adminPort: $(( $4 + 5 ))
rpc:
  enable: true
  gatewayaddr: 127.0.0.1:$5
  grpcaddr: 127.0.0.1:$6
  trytx: false
  exectx: false
  allowOrigins:
    - "*"
debug:
  listenaddr: 127.0.0.1:$7
log:
  filelog:
    path: ${10}
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
}

WITNESS_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
WITNESS2_KEY="4MZvb9qqUrcTNBf4vjwzoxvEg95a9UFZMLqsAxAXKZbY7wqvKQy4LU2BVWBKzysNrfi4oJQqPddk6PJ7wr9BXcWu"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
rm -rf storageA4 p2pA4 logsA4 storageB4 p2pB4 logsB4
mkdir -p storageA4 p2pA4 logsA4 storageB4 p2pB4 logsB4

sep "boot A"
mkcfg /tmp/a4.yml producer000 "$WITNESS_KEY" 30000 30001 30002 30003 p2pA4 storageA4 logsA4 '""'
(./bin/iserver -f /tmp/a4.yml > nodeA4.log 2>&1 & echo $! > /tmp/nodeA4.pid)
wait_rpc 30001 || { echo "A never ready"; tail -30 nodeA4.log; exit 1; }
AID=$(curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin)['network']['id'])")
sep "boot B seed A"
mkcfg /tmp/b4.yml producer001 "$WITNESS2_KEY" 31000 31001 31002 31003 p2pB4 storageB4 logsB4 "/ip4/127.0.0.1/tcp/30000/ipfs/$AID"
(./bin/iserver -f /tmp/b4.yml > nodeB4.log 2>&1 & echo $! > /tmp/nodeB4.pid)
wait_rpc 31001 || { echo "B never ready"; tail -30 nodeB4.log; exit 1; }
sleep 12
sep "both alive: A=$(alive /tmp/nodeA4.pid) B=$(alive /tmp/nodeB4.pid) | A=$(head_of 30001) | B=$(head_of 31001)"

IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw4 --expiration 90)
rm -rf /tmp/iw4; mkdir -p /tmp/iw4
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1

sep "create fresh non-admin account crashacct (new random keys) with gas+ram+balance"
timeout 120 "${IW[@]}" account create crashacct --account admin --initial_balance 100 --initial_gas_pledge 60 --initial_ram 20000 2>&1 | tail -4
sleep 3
"${IW[@]}" account view crashacct 2>&1 | head -8

sep "crashacct creates its own token721 symbol"
timeout 120 "${IW[@]}" call token721.iost create '["negidx4","crashacct",5]' --account crashacct 2>&1 | grep -aE "statusCode|message" | head -3
sleep 4
sep "node states: A=$(alive /tmp/nodeA4.pid) B=$(alive /tmp/nodeB4.pid)"

sep "balances before"
"${IW[@]}" balance crashacct 2>&1 | head -12
sep "crashacct sends negative-index tx (full output)"
timeout 90 "${IW[@]}" call token721.iost tokenOfOwnerByIndex '["negidx4","crashacct",-1]' --account crashacct 2>&1 | tail -25
sep "retry once"
timeout 90 "${IW[@]}" call token721.iost tokenOfOwnerByIndex '["negidx4","crashacct",-1]' --account crashacct 2>&1 | tail -25

sep "watch 30 s"
for i in $(seq 1 10); do
  sleep 3
  echo "t=$((i*3))s A=$(alive /tmp/nodeA4.pid) B=$(alive /tmp/nodeB4.pid) A:$(head_of 30001) B:$(head_of 31001)"
done
sep "panics"
echo "-- A"; grep -aiE "panic|index out of range" nodeA4.log | head -4
echo "-- B"; grep -aiE "panic|index out of range" nodeB4.log | head -4
sep "generate lines tail A"; grep -E "Generate block" nodeA4.log | tail -3
sep "generate lines tail B"; grep -E "Generate block" nodeB4.log | tail -3
