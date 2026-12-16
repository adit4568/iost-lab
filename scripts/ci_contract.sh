#!/usr/bin/env bash
# Contract-execution E2E battery v2: publish, VM authz boundary, VM DoS/liveness, storage semantics.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw

sep() { echo; echo "===== $* ====="; }
try() { echo "--- $*"; "$@" 2>&1 | tail -10; }
node_state() {
  local alive="dead" rss="-"
  kill -0 "$(cat /tmp/node.pid)" 2>/dev/null && alive="alive"
  [ "$alive" = alive ] && rss=$(awk '/VmRSS/{print $2/1024" MB"}' /proc/"$(cat /tmp/node.pid)"/status)
  echo "NODE: $alive rss=$rss height=$(curl -s -m 4 -X POST 127.0.0.1:30001/getNodeInfo -d '{}' | grep -o '"head_block":"[0-9]*"' | head -1)"
}
publish() { # path abi label
  local out id
  out=$("${IW[@]}" publish "$1" "$2" --account admin 2>&1)
  echo "$out" | tail -6
  id=$(echo "$out" | grep -o 'Contract[1-9A-HJ-NP-Za-km-z]\{20,\}' | tail -1)
  echo "PUBLISHED_ID[$3]=$id"
  echo "$id" > "/tmp/conid_$3"
}

sep "import keys"
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -1

sep "gas + ram for admin"
try "${IW[@]}" sys gas-pledge 100 --account admin
try "${IW[@]}" sys ram-buy 200000 --account admin

sep "fund producer000"
try "${IW[@]}" transfer producer000 50 --account admin
try "${IW[@]}" balance producer000

sep "publish Test + Attacker"
publish test/native/test_data/test.js test/native/test_data/test.js.abi test
publish scripts/attacker.js scripts/attacker.js.abi atk
TCON=$(cat /tmp/conid_test); ACON=$(cat /tmp/conid_atk)
sleep 3
echo "TCON=$TCON ACON=$ACON"

sep "call Test.number (VM works)"
try "${IW[@]}" call "$TCON" number '[]' --account admin

sep "storage read after init"
curl -s -m 5 -X POST 127.0.0.1:30001/getContractStorage -d "{\"id\":\"$TCON\",\"key\":\"num\",\"byField\":\"\"}"; echo

sep "authz: attacker contract tries transferFrom victim withAuth"
try "${IW[@]}" call "$ACON" tryStealWithAuth '["admin","admin","1.00000000"]' --account producer000
node_state

sep "authz: attacker contract tries transferFrom victim plain call"
try "${IW[@]}" call "$ACON" tryStealNoAuth '["admin","admin","1.00000000"]' --account producer000
node_state

sep "balances after steal attempts (must be unchanged)"
try "${IW[@]}" balance admin
try "${IW[@]}" balance producer000

sep "VM DoS: infinite JS loop"
try "${IW[@]}" call "$ACON" loop '[]' --account admin
node_state

sep "VM recursion depth"
try "${IW[@]}" call "$ACON" deep "[\"$ACON\", 12]" --account admin
node_state

sep "VM big string alloc (2^26 bytes)"
try "${IW[@]}" call "$ACON" bigalloc '[]' --account admin
node_state

sep "VM storage write 100KB value"
try "${IW[@]}" call "$ACON" storeBig '[100000]' --account admin
node_state

sep "storage semantics: put-del-get in one tx"
try "${IW[@]}" call "$ACON" rwdel '[]' --account admin
curl -s -m 5 -X POST 127.0.0.1:30001/getContractStorage -d "{\"id\":\"$ACON\",\"key\":\"k\",\"byField\":\"\"}"; echo

sep "storage semantics: map put-del-get in one tx"
try "${IW[@]}" call "$ACON" mapdel '[]' --account admin
curl -s -m 5 -X POST 127.0.0.1:30001/getContractStorage -d "{\"id\":\"$ACON\",\"key\":\"m\",\"byField\":\"a\"}"; echo

sep "native token721 create (numeric arg)"
try "${IW[@]}" call token721.iost create '["labsym","admin",100]' --account admin
try "${IW[@]}" call token721.iost issue '["labsym","admin","{\"name\":\"n1\"}"]' --account admin
try "${IW[@]}" call token721.iost transfer '["labsym","admin","producer000","0"]' --account admin
try "${IW[@]}" call token721.iost transfer '["labsym","producer000","admin","0"]' --account admin
try "${IW[@]}" call token721.iost transfer '["labsym","admin","producer000","1"]' --account producer000
node_state

gas_dump() {
  echo "-- KV keys of gas.iost (first 100):"
  curl -s -m 5 -X POST 127.0.0.1:30001/listContractStorage -d '{"id":"gas.iost","limit":100,"storageType":0}' | head -c 1200; echo
  echo "-- MAP keys of gas.iost (first 100):"
  curl -s -m 5 -X POST 127.0.0.1:30001/listContractStorage -d '{"id":"gas.iost","limit":100,"storageType":1}' | head -c 1200; echo
}
sep "gas state before"
gas_dump
sep "pledge 10 to producer000"
try "${IW[@]}" call gas.iost pledge '["admin","producer000","10.00000000"]' --account admin
sep "gas state after pledge 10"
gas_dump
sep "unpledge 20 (more than the 10 pledged to producer000) - full output"
"${IW[@]}" call gas.iost unpledge '["admin","producer000","20.00000000"]' --account admin 2>&1 | grep -aE "statusCode|message|returns|funcName|content|SUCCESS|ERROR" | head -20
sleep 3
sep "gas state after over-unpledge"
gas_dump
sep "control: unpledge 999999 to read reported totals"
"${IW[@]}" call gas.iost unpledge '["admin","producer000","999999.00000000"]' --account admin 2>&1 | grep -aE "statusCode|message|unpledge too much|SUCCESS|ERROR" | head -10
node_state

sep "memory growth per 20 ordinary transfers"
R0=$(awk '/VmRSS/{print $2}' /proc/$(cat /tmp/node.pid)/status)
for i in $(seq 1 20); do "${IW[@]}" transfer producer000 0.00000001 --account admin >/dev/null 2>&1; done
sleep 2
R1=$(awk '/VmRSS/{print $2}' /proc/$(cat /tmp/node.pid)/status)
echo "RSS before=$((R0/1024)) MB after=$((R1/1024)) MB delta=$(((R1-R0)/1024)) MB"
node_state

sep "node final state"
node_state
sep "vm error lines"
grep -aiE "panic|fatal|out of gas|execution killed|timeout|vm error|TerminateExecution" node.log | tail -30
