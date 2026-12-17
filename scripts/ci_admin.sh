#!/usr/bin/env bash
# p2p admin HTTP surface: /closerandpeer with an empty neighbour list + blacklist handlers.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
cat > /tmp/a.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
  maxTxLimitTime: 200
db:
  ldbpath: storageA
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pA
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
    path: logsA
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageA p2pA logsA; mkdir -p storageA p2pA logsA
./bin/iserver -f /tmp/a.yml > nodeA.log 2>&1 &
echo $! > /tmp/node.pid
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
echo "===== admin /ping"; curl -s -m 4 http://127.0.0.1:30005/ping; echo
echo "===== admin /stats"; curl -s -m 4 http://127.0.0.1:30005/stats | head -8
echo "===== /closerandpeer with ZERO neighbours"; curl -s -m 4 -o /tmp/crp.out -w 'http=%{http_code} bytes=%{size_download}\n' http://127.0.0.1:30005/closerandpeer; head -2 /tmp/crp.out
sleep 2
echo "===== node alive after closerandpeer?"; kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo DEAD
echo "===== panic trace?"; grep -a -A8 "panic" nodeA.log | head -14
echo "===== /putipblack tanpa param"; curl -s -m 4 "http://127.0.0.1:30005/putipblack"; echo
echo "===== /putpidblack id ngawur"; curl -s -m 4 "http://127.0.0.1:30005/putpidblack?pid=zzz"; echo
echo "===== /closepeer id ngawur"; curl -s -m 4 "http://127.0.0.1:30005/closepeer?pid=zzz"; echo
echo "===== second /closerandpeer"; curl -s -m 4 -o /dev/null -w 'http=%{http_code}\n' http://127.0.0.1:30005/closerandpeer
sleep 2; kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo DEAD
kill "$(cat /tmp/node.pid)" 2>/dev/null
