#!/usr/bin/env bash
# PublishTx malformed-message matrix against a live lab node.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
cat > /tmp/t.yml <<YML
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
  ldbpath: storageT
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pT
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
    path: logsT
    level: debug
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageT p2pT logsT; mkdir -p storageT p2pT logsT
(./bin/iserver -f /tmp/t.yml > nodeT.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 8
PID=$(curl -s -m 5 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | python3 -c "import sys,json;d=json.load(sys.stdin);print(d.get('network',{}).get('id',''))" 2>/dev/null)
echo "node peer id: ${PID:0:20}..."
LIVE_ADDR="/ip4/127.0.0.1/tcp/30000/p2p/$PID" LIVE_CHAIN=1020 RPC_GW=http://127.0.0.1:30001 \
  go test -tags live ./p2p -run TestTxMatrix -v -count=1 2>&1 | tail -40
echo "===== node alive check"
kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo DEAD
echo "===== txpool/verify log lines"
grep -aiE "decode tx error|VerifyError|Add tx failed|panic|TimeError|invalid chain_id" logsT/*.log 2>/dev/null | head -12
tail -4 nodeT.log
