#!/usr/bin/env bash
# Two-witness POB lab run to the first vote epoch (block 1200) with ZERO votes cast.
# Watches for the vote_producer.iost/stat path clearing pendingProducerList and the
# witness-index arithmetic (slot % len(active)) with an empty active list.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
export CGO_ENABLED=1
export CGO_CFLAGS="-I$PWD/vm/v8vm/v8/include/_linux_amd64"
export CGO_LDFLAGS="-L$PWD/vm/v8vm/v8/libv8/_linux_amd64"
sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2/1024" MB"}' /proc/"$(cat $1)"/status 2>/dev/null || echo dead; }
info_of() { curl -s -m 5 -X POST "127.0.0.1:$1/getChainInfo" -d '{}' 2>/dev/null; }
num_of() { info_of "$1" | python3 -c "import sys,json
try:
 d=json.load(sys.stdin);print(d.get('head_block',''),d.get('lib_block',''))
except Exception: print('')" 2>/dev/null; }
wait_rpc() { for _ in $(seq 1 60); do info_of "$1" | grep -q head_block && return 0; sleep 2; done; return 1; }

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
rm -rf storageA p2pA logsA storageB p2pB logsB
mkdir -p storageA p2pA logsA storageB p2pB logsB

sep "boot A + B"
mkcfg /tmp/a.yml producer000 "$WITNESS_KEY" 30000 30001 30002 30003 p2pA storageA logsA '""'
./bin/iserver -f /tmp/a.yml > nodeA.log 2>&1 &
echo $! > /tmp/nodeA.pid
wait_rpc 30001 || { echo "A never ready"; tail -30 nodeA.log; exit 1; }
AID=$(curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin)['network']['id'])")
echo "A peer id: $AID  A=$(num_of 30001)  rss: $(rss /tmp/nodeA.pid)"
mkcfg /tmp/b.yml producer001 "$WITNESS2_KEY" 31000 31001 31002 31003 p2pB storageB logsB "/ip4/127.0.0.1/tcp/30000/ipfs/$AID"
./bin/iserver -f /tmp/b.yml > nodeB.log 2>&1 &
echo $! > /tmp/nodeB.pid
wait_rpc 31001 || { echo "B never ready"; tail -30 nodeB.log; exit 1; }
echo "B=$(num_of 31001)  rss: $(rss /tmp/nodeB.pid)"

sep "run to vote epoch 1200 (poll 20s, max 35 min)"
start=$(date +%s)
pre_done=0
while :; do
  sleep 20
  read -r AH AL <<< "$(num_of 30001)"
  read -r BH BL <<< "$(num_of 31001)"
  aliveA=$(kill -0 "$(cat /tmp/nodeA.pid)" 2>/dev/null && echo y || echo n)
  aliveB=$(kill -0 "$(cat /tmp/nodeB.pid)" 2>/dev/null && echo y || echo n)
  printf 't+%4ss A=%s/%s(%s) B=%s/%s(%s) rssA=%s rssB=%s\n' "$(( $(date +%s)-start ))" "${AH:-?}" "${AL:-?}" "$aliveA" "${BH:-?}" "${BL:-?}" "$aliveB" "$(rss /tmp/nodeA.pid)" "$(rss /tmp/nodeB.pid)"
  if [ "$aliveA" = n ] || [ "$aliveB" = n ] || [ -z "${AH:-}" ] || [ -z "${BH:-}" ]; then
    echo "NODE DOWN / RPC EMPTY — dump last 60 log lines:"
    echo "--- nodeA.log"; tail -60 nodeA.log
    echo "--- nodeB.log"; tail -60 nodeB.log
    break
  fi
  if [ "${AH:-0}" -gt 80 ] && [ "${BH:-0}" -gt 80 ]; then
    echo "both nodes progressed past block 80 normally"
    break
  fi
  if [ $(( $(date +%s)-start )) -gt 300 ]; then echo "timeout 5min"; break; fi
  if [ "$AH" = "${lastA:-}" ]; then stall=$(( ${stall:-0} + 1 )); else stall=0; fi
  lastA="$AH"
  if [ "$stall" -ge 3 ]; then echo "STALLED at head $AH"; tail -30 nodeA.log; tail -30 nodeB.log; break; fi
done

sep "contract storage after vote epoch"
for port in 30001 31001; do
  echo "-- port $port head=$(num_of $port)"
  for key in pendingProducerList currentProducerList producerNumber; do
    echo -n "   $key: "
    curl -s -m 5 -X POST "127.0.0.1:$port/getContractStorage" -d "{\"id\":\"vote_producer.iost\",\"key\":\"$key\",\"field\":\"\",\"by_longest_chain\":true}" | head -c 400
    echo
  done
done

echo "-- base.iost dbg_stat (port 30001)"
curl -s -m 5 -X POST "127.0.0.1:30001/getContractStorage" -d '{"id":"base.iost","key":"dbg_stat","field":"","by_longest_chain":true}' | head -c 500
echo

echo "-- vote_producer dbg_stat2 (port 30001)"
curl -s -m 5 -X POST "127.0.0.1:30001/getContractStorage" -d '{"id":"vote_producer.iost","key":"dbg_stat2","field":"","by_longest_chain":true}' | head -c 1200
echo

sep "log grep: vote/pending/witness/panic"
for f in nodeA.log nodeB.log; do
  echo "--- $f"
  grep -iE "panic|divide by zero|pending producer|inconsistent pending|update node|Set Root active|activelist|vote_producer|Generate block" "$f" | tail -40
done
sep "kill"
kill "$(cat /tmp/nodeA.pid)" "$(cat /tmp/nodeB.pid)" 2>/dev/null
sleep 2
echo done
