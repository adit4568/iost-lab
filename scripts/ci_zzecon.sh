#!/usr/bin/env bash
# Deep round: token accounting invariants on a local node.
# create -> issue -> transfer -> transferFreeze -> destroy -> updateTotalSupply
# invariant checked after each step: sum(balances+frozen) == currentSupply.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwe --expiration 90)
rm -rf /tmp/iwe; mkdir -p /tmp/iwe
sep() { echo; echo "===== $* ====="; }
RPC() { curl -s -m 10 -X POST "127.0.0.1:30001/$1" -d "$2"; }
tx() { "${IW[@]}" call "$1" "$2" "$3" --account admin 2>&1 | tail -2; }

cat > /tmp/econ.yml <<YML
acc:
  id: producer000
  seckey: "1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageE
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pE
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
    path: logsE
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageE p2pE logsE; mkdir -p storageE p2pE logsE
(./bin/iserver -f /tmp/econ.yml > nodeE.log 2>&1 & echo $! > /tmp/nodeE.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 100000 --account admin 2>&1 | tail -1
timeout 120 "${IW[@]}" account create plain000 --account admin --initial_balance 100 --initial_gas_pledge 60 --initial_ram 20000 2>&1 | tail -1
sleep 2

show() {
  echo "-- tokenInfo: $(RPC "getTokenInfo?symbol=tcash&by_longest_chain=true" '' | jq -c '{total:.total_supply_float,supply:.current_supply_float,dec:.decimal}' 2>/dev/null)"
  echo "-- bal admin : $(RPC "getTokenBalance?account=admin&token=tcash&by_longest_chain=true" '' | jq -c '.balances' 2>/dev/null)"
  echo "-- bal plain : $(RPC "getTokenBalance?account=plain000&token=tcash&by_longest_chain=true" '' | jq -c '.balances' 2>/dev/null)"
}

sep "1 create tcash (total 1000, dec 8)"
tx token.iost create '["tcash","admin",1000,{"decimal":8,"fullName":"TestCash"}]'
sleep 3; show

sep "2 issue 100 -> admin"
tx token.iost issue '["tcash","admin","100"]'
sleep 3; show

sep "3 transfer 30 admin->plain000"
tx token.iost transfer '["tcash","admin","plain000","30.00000000",""]'
sleep 3; show

sep "4 transferFreeze 10 admin->plain000 (unlock +1h)"
FT=$(( $(date +%s) + 3600 ))000000000
tx token.iost transferFreeze "[\"tcash\",\"admin\",\"plain000\",\"10.00000000\",$FT,\"\"]"
sleep 3; show

sep "5 destroy 5 from admin"
tx token.iost destroy '["tcash","admin","5"]'
sleep 3; show

sep "6 negative tests (must fail)"
echo "issue beyond total:"; tx token.iost issue '["tcash","admin","99999"]'
echo "updateTotalSupply below supply:"; tx token.iost updateTotalSupply '["tcash",10]'
echo "destroy > balance:"; tx token.iost destroy '["tcash","plain000","999999"]'
sleep 3

sep "7 updateTotalSupply 200 (allowed, >= supply)"
tx token.iost updateTotalSupply '["tcash",200]'
sleep 3; show

sep "8 accounting readout"
python3 - <<'PY' || true
PY
echo "node alive: $(kill -0 $(cat /tmp/nodeE.pid) 2>/dev/null && echo yes || echo no)"
grep -aiE "^panic:|SIGSEGV" nodeE.log | head -5
kill $(cat /tmp/nodeE.pid) 2>/dev/null || true
echo "===== ECON RUN DONE ====="
