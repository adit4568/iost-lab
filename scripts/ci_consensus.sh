#!/usr/bin/env bash
# Two-node lab: A produces (witness), B is an observer that syncs. Then a non-witness peer forges blocks.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
export CGO_ENABLED=1
export CGO_CFLAGS="-I$PWD/vm/v8vm/v8/libv8/include/_linux_amd64"
export CGO_LDFLAGS="-L$PWD/vm/v8vm/v8/libv8/_linux_amd64"
sep() { echo; echo "===== $* ====="; }
rss() { awk '/VmRSS/{print $2/1024" MB"}' /proc/"$(cat $1)"/status 2>/dev/null || echo dead; }
head_of() { curl -s -m 5 -X POST "127.0.0.1:$1/getChainInfo" -d '{}' | /usr/bin/env python3 -c "import sys,json;d=json.load(sys.stdin);print(d.get('head_block'),d.get('lib_block'),d.get('head_block_hash'))" 2>/dev/null; }
wait_rpc() { for _ in $(seq 1 60); do curl -s -m 2 -X POST "127.0.0.1:$1/getChainInfo" -d '{}' | grep -q head_block && return 0; sleep 2; done; return 1; }

mkcfg() { # file accid seckey p2p gw grpc debug datapath ldb logs seed
cat > "$1" <<YML
acc:
  id: $2
  seckey: $3
  algorithm: ed25519
genesis: config/genesis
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
OBS_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
rm -rf storageA p2pA logsA storageB p2pB logsB
mkdir -p storageA p2pA logsA storageB p2pB logsB

sep "boot A (witness producer000)"
mkcfg /tmp/a.yml producer000 "$WITNESS_KEY" 30000 30001 30002 30003 p2pA storageA logsA '""'
(./bin/iserver -f /tmp/a.yml > nodeA.log 2>&1 & echo $! > /tmp/nodeA.pid)
wait_rpc 30001 || { echo "A never ready"; tail -20 nodeA.log; exit 1; }
AID=$(curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | /usr/bin/env python3 -c "import sys,json;print(json.load(sys.stdin)['network']['id'])")
echo "A peer id: $AID  head: $(head_of 30001)  rss: $(rss /tmp/nodeA.pid)"

sep "boot B (observer, seed = A)"
mkcfg /tmp/b.yml admin "$OBS_KEY" 31000 31001 31002 31003 p2pB storageB logsB "/ip4/127.0.0.1/tcp/30000/ipfs/$AID"
(./bin/iserver -f /tmp/b.yml > nodeB.log 2>&1 & echo $! > /tmp/nodeB.pid)
wait_rpc 31001 || { echo "B never ready"; tail -20 nodeB.log; exit 1; }
echo "B head: $(head_of 31001)  rss: $(rss /tmp/nodeB.pid)"

sep "sync check (30 s)"
for i in 1 2 3; do sleep 10; echo "  A=$(head_of 30001)"; echo "  B=$(head_of 31001)"; done

sep "B peers / sync evidence"
curl -s -m 5 -X POST 127.0.0.1:31001/getNodeInfo -d '{}' | head -c 300; echo
grep -acE "Syncing block|linked block|Add block|verify block" nodeB.log 2>/dev/null | sed 's/^/  nodeB sync lines: /'

sep "forged block: non-witness extends A's head"
HS=$(head_of 30001 | awk '{print $1" "$3}')
LIVE_ADDR="/ip4/127.0.0.1/tcp/30000/p2p/$AID" LIVE_CHAIN=1020 RPC_GW="http://127.0.0.1:30001" \
  LIVE_HEAD="$(echo $HS | cut -d" " -f1)" LIVE_HEADHASH="$(echo $HS | cut -d" " -f2)" \
  LIVE_MTYPE=resp go test -tags live -count=1 ./p2p -run TestForgeBlock -v 2>&1 | tee /tmp/forge_resp.raw | grep -aE "before head|forged block|sent frame|after head|accepted_forged|PASS|FAIL|panic|HEAD CHANGED" || true
echo "  --- second pass as NewBlock gossip ---"
LIVE_ADDR="/ip4/127.0.0.1/tcp/30000/p2p/$AID" LIVE_CHAIN=1020 RPC_GW="http://127.0.0.1:30001" \
  LIVE_HEAD="$(echo $HS | cut -d" " -f1)" LIVE_HEADHASH="$(echo $HS | cut -d" " -f2)" \
  go test -tags live -count=1 ./p2p -run TestForgeBlock -v 2>&1 | tee /tmp/forge_gossip.raw | grep -aE "before head|forged block|sent frame|after head|accepted_forged|PASS|FAIL|panic|HEAD CHANGED" || true

sep "A after forged frames"
echo "  A=$(head_of 30001) rss=$(rss /tmp/nodeA.pid)"
echo "  B=$(head_of 31001)"
echo "  rejection log lines:"; grep -aiE "verify block basics failed|verify block execute failed|VerifyBlockHead|number .*higher|lower than|duplicate received" nodeA.log | tail -10
echo "  node alive: A=$(kill -0 "$(cat /tmp/nodeA.pid)" 2>/dev/null && echo yes || echo no) B=$(kill -0 "$(cat /tmp/nodeB.pid)" 2>/dev/null && echo yes || echo no)"
