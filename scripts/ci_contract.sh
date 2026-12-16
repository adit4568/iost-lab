#!/usr/bin/env bash
# Contract-execution E2E battery against the local (isolated) chain. 127.0.0.1 only, chain id 1020.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw

sep() { echo; echo "===== $* ====="; }
try() { echo "--- $*"; "$@" 2>&1 | tail -8; }

sep "import keys"
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -2
"${IW[@]}" account import producer000 "$PROD_KEY" 2>&1 | tail -2
"${IW[@]}" account view admin --account admin 2>&1 | head -6

sep "balance (genesis funded admin)"
try "${IW[@]}" balance admin

sep "gas pledge + ram buy for admin"
try "${IW[@]}" sys gas-pledge 100 --account admin
try "${IW[@]}" sys ram-buy 10000 --account admin

sep "fund producer000 (second identity for authz probes)"
try "${IW[@]}" transfer admin producer000 50.00000000 --account admin
try "${IW[@]}" balance producer000

sep "publish test contract"
"${IW[@]}" publish test/native/test_data/test.js test/native/test_data/test.js.abi testc --account admin 2>&1 | tail -10
sleep 4
sep "call published contract"
try "${IW[@]}" call testc number '[]' --account admin
try "${IW[@]}" call testc number '[]' --account producer000

sep "token.iost transfer negative amount"
try "${IW[@]}" call token.iost transfer '["iost","admin","producer000","-1000000.00000000","neg"]' --account admin

sep "token.iost transfer int64 max"
try "${IW[@]}" call token.iost transfer '["iost","admin","producer000","92233720368.54775807","max"]' --account admin

sep "token.iost transfer overflow"
try "${IW[@]}" call token.iost transfer '["iost","admin","producer000","92233720368.54775808","ovf"]' --account admin

sep "token.iost transfer zero"
try "${IW[@]}" call token.iost transfer '["iost","admin","producer000","0.00000000","zero"]' --account admin

sep "token.iost issue by non-issuer (admin)"
try "${IW[@]}" call token.iost issue '["iost","admin","1000.00000000"]' --account admin

sep "token.iost transfer from someone else (authz)"
try "${IW[@]}" call token.iost transfer '["iost","producer000","admin","1.00000000","steal"]' --account admin

sep "token721 create + issue + transfer"
try "${IW[@]}" call token721.iost create '["labsym","admin","100"]' --account admin
try "${IW[@]}" call token721.iost issue '["labsym","admin","{\"name\":\"n1\"}"]' --account admin
try "${IW[@]}" call token721.iost transfer '["labsym","producer000","admin","0",""]' --account producer000
try "${IW[@]}" call token721.iost transfer '["labsym","admin","producer000","0",""]' --account admin

sep "domain link + steal"
try "${IW[@]}" call domain.iost link '["labdomain","QmTestCid"]' --account admin
try "${IW[@]}" call domain.iost transfer '["labdomain","producer000"]' --account producer000
try "${IW[@]}" call domain.iost transfer '["labdomain","producer000"]' --account admin

sep "gas.iost unpledge more than pledged"
try "${IW[@]}" call gas.iost unpledge '["admin","admin","999999999.00000000"]' --account admin

sep "system.iost setCode on foreign contract (unauthorized)"
try "${IW[@]}" call system.iost setCode '["testc","class X {}"]' --account producer000

sep "system.iost setCode on own account name contract (unauthorized)"
try "${IW[@]}" call system.iost setCode '["producer000","class X {}"]' --account producer000

sep "rpc: contract storage + account"
curl -s -m 5 -X POST 127.0.0.1:30001/getContractStorage -d '{"id":"testc","key":"number","byField":""}' | head -c 400; echo
curl -s -m 5 -X POST 127.0.0.1:30001/getTokenBalance -d '{"account":"producer000","token":"iost"}' | head -c 400; echo

sep "node alive?"
if kill -0 "$(cat /tmp/node.pid)" 2>/dev/null; then echo "alive rss=$(awk '/VmRSS/{print $2/1024" MB"}' /proc/$(cat /tmp/node.pid)/status)"; else echo DEAD; tail -25 node.log; fi
sep "vm error lines in node.log (tail)"
grep -aiE "panic|fatal|out of gas|execution killed|vm error" node.log | tail -30
