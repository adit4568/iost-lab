#!/usr/bin/env bash
# Reachability probe for decimal overflow in gas.iost pledge():
#   limitDelta overflowed (Mul returns nil + sets Err) but gasDelta did NOT ->
#   guard passes -> limitOld.Add(nil) -> nil pointer dereference inside tx execution.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
IW=(./bin/iwallet -s "1rANSfcRzrHkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB" --account producer000 -u 127.0.0.1:30002)
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
AD=(./bin/iwallet -s "$ADMIN_KEY" --account admin -u 127.0.0.1:30002)
sep() { echo; echo "===== $* ====="; }
head_of() { curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | /usr/bin/env python3 -c "import sys,json;d=json.load(sys.stdin);print(d.get('head_block'),d.get('head_block_hash'))" 2>/dev/null; }
alive() { kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo yes || echo no; }

cat > /tmp/n.yml <<YML
acc:
  id: producer000
  seckey: "1rANSfcRzrHkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
  maxTxLimitTime: 200
db:
  ldbpath: storageG
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pG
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
    path: logsG
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageG p2pG logsG; mkdir -p storageG p2pG logsG
(./bin/iserver -f /tmp/n.yml > nodeG.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6

sep "baseline"
echo "  head=$(head_of)  alive=$(alive)  rss=$(awk '/VmRSS/{print $2/1024" MB"}' /proc/"$(cat /tmp/node.pid)"/status)"

sep "sanity: pledge that overflows both deltas (should be rejected, node must NOT die)"
timeout 40 "${AD[@]}" call gas.iost pledge '["admin","producer000","9223372036854775807"]' 2>&1 | grep -aE "statusCode|message|SUCCESS|ERROR|gas overflow" | head -6
sleep 3; echo "  alive=$(alive)  head=$(head_of)"

sep "attack: pledge 307445734.56182587 (limitDelta overflows, gasDelta does not)"
timeout 40 "${AD[@]}" call gas.iost pledge '["admin","producer000","307445734.56182587"]' 2>&1 | tee /tmp/pl.out | grep -aE "statusCode|message|SUCCESS|ERROR|panic|runtime error" | head -10
sleep 5
echo "  alive=$(alive)  head=$(head_of)  rss=$(awk '/VmRSS/{print $2/1024" MB"}' /proc/"$(cat /tmp/node.pid)"/status 2>/dev/null || echo dead)"

sep "node log tail"
tail -25 nodeG.log

sep "panic / fatal lines"
grep -anE "panic:|nil pointer|Fatalf|fatal error|SIGSEGV" nodeG.log | tail -10

sep "storage after"
curl -s -m 5 -X POST 127.0.0.1:30001/listContractStorage -d '{"id":"gas.iost","limit":40,"storageType":0}' | head -c 800; echo
