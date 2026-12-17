#!/usr/bin/env bash
# token.iost v5 transferNamespace: is it even reachable on a v4.10.0 chain?
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw
sep() { echo; echo "===== $* ====="; }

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
  ldbpath: storageN
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pN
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
    path: logsN
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageN p2pN logsN; mkdir -p storageN p2pN logsN
(./bin/iserver -f /tmp/n.yml > nodeN.log 2>&1 & echo $! > /tmp/node.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1

sep "1) which ABI version is live for token.iost"
"${IW[@]}" call token.iost balanceOf '["iost","admin"]' --account admin 2>&1 | grep -aE "statusCode|returns|SUCCESS|ERROR" | head -4
sep "2) try v5-only method transferNamespace (expect: abi/not found if v6 active)"
timeout 60 "${IW[@]}" call token.iost transferNamespace '["producer000","producer000","admin"]' --account admin 2>&1 | grep -aE "statusCode|message|SUCCESS|ERROR|not found|unknown" | head -6
sep "3) try creating a namespaced symbol abc.def (v6 create rejects dots if v1 validator is active)"
timeout 60 "${IW[@]}" call token.iost create '["abc.def","admin",100,"{}"]' --account admin 2>&1 | grep -aE "statusCode|message|SUCCESS|ERROR|invalid character" | head -6
sep "4) v6 recycle stub"
timeout 60 "${IW[@]}" call token.iost recycle '["abc"]' --account admin 2>&1 | grep -aE "statusCode|message|SUCCESS|ERROR|permission denied" | head -6
sep "5) control: create a normal token and read it back"
timeout 60 "${IW[@]}" call token.iost create '["nsvalid","admin",1000,"{}"]' --account admin 2>&1 | grep -aE "statusCode|message|SUCCESS|ERROR" | head -4
curl -s -m 8 -X POST 127.0.0.1:30001/listContractStorage -d '{"id":"token.iost","limit":100,"storageType":1}' | grep -o 'TI[a-z._]*' | sort -u | head -10
sep "node alive"
kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && echo alive || echo dead
tail -6 nodeN.log
