#!/usr/bin/env bash
# Atomicity of a failed sub-call: does storage written by a contract that throws inside
# blockchain.call(bid, "boom", []) survive when the OUTER contract catches the exception?
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw
sep() { echo; echo "===== $* ====="; }
store() { curl -s -m 8 -X POST 127.0.0.1:30001/listContractStorage -d "{\"id\":\"$1\",\"limit\":50,\"storageType\":0}"; }
alive() { kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo yes || echo no; }

cat > /tmp/n.yml <<YML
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
  ldbpath: storageM
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pM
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
    path: logsM
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageM p2pM logsM; mkdir -p storageM p2pM logsM
(./bin/iserver -f /tmp/n.yml > nodeM.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1

sep "publish contract B (writes then throws) and A (catches)"
PB=$("${IW[@]}" publish scripts/mvcc_b.js scripts/mvcc_b.abi --account admin 2>&1)
echo "$PB" | grep -aE "SUCCESS|ERROR" | head -3
BID=$(echo "$PB" | grep -o 'Contract[1-9A-HJ-NP-Za-km-z]\{20,\}' | tail -1)
PA=$("${IW[@]}" publish scripts/mvcc_a.js scripts/mvcc_a.abi --account admin 2>&1)
echo "$PA" | grep -aE "SUCCESS|ERROR" | head -3
AID_C=$(echo "$PA" | grep -o 'Contract[1-9A-HJ-NP-Za-km-z]\{20,\}' | tail -1)
echo "B=$BID"; echo "A=$AID_C"

sep "storage of B before anything"
store "$BID"; echo

sep "control: call B.good() directly -> storage must contain good=ok"
timeout 60 "${IW[@]}" call "$BID" good '[]' --account producer000 2>&1 | grep -aE "statusCode|SUCCESS|ERROR" | head -3
store "$BID"; echo

sep "test: call A.tryboom(B) -> B writes 'leak' then throws; A catches"
timeout 60 "${IW[@]}" call "$AID_C" tryboom "[\"$BID\"]" --account producer000 2>&1 | grep -aE "statusCode|message|SUCCESS|ERROR|returns" | head -8
sep "storage of B after the failed sub-call (leak present => atomicity break)"
store "$BID"; echo
sep "storage of A (aftercatch should exist)"
store "$AID_C"; echo

sep "node alive"
echo "  alive=$(alive)"
tail -12 nodeM.log
