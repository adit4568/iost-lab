#!/usr/bin/env bash
# Contract-execution E2E battery against the local (isolated) chain.
# Everything stays on 127.0.0.1; chain id 1020; genesis-funded admin account is ours.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --account_dir /tmp/iw --expiration 60)
rm -rf /tmp/iw; mkdir -p /tmp/iw

sep() { echo; echo "===== $* ====="; }
try() { echo "--- $*"; "$@" 2>&1 | tail -6; }

sep "import admin key"
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -3
"${IW[@]}" account view admin --account admin 2>&1 | head -8

sep "balance / ram"
try "${IW[@]}" balance --account admin
try "${IW[@]}" ram --account admin

sep "publish test contract"
"${IW[@]}" publish test/native/test_data/test.js test/native/test_data/test.js.abi testc --account admin 2>&1 | tail -8
sleep 3
sep "call published contract"
try "${IW[@]}" call testc number '[]' --account admin

sep "native: token.iost transfer negative amount"
try "${IW[@]}" call token.iost transfer '["iost","admin","admin","-1000000.00000000","neg"]' --account admin

sep "native: token.iost transfer int64 max (92233720368.54775807)"
try "${IW[@]}" call token.iost transfer '["iost","admin","admin","92233720368.54775807","max"]' --account admin

sep "native: token.iost transfer overflow (92233720368.54775808)"
try "${IW[@]}" call token.iost transfer '["iost","admin","admin","92233720368.54775808","ovf"]' --account admin

sep "native: token.iost transfer zero"
try "${IW[@]}" call token.iost transfer '["iost","admin","admin","0.00000000","zero"]' --account admin

sep "native: token.iost issue by non-issuer"
try "${IW[@]}" call token.iost issue '["iost","admin","1000.00000000"]' --account admin

sep "native: token721 create + issue + transfer by non-owner"
try "${IW[@]}" call token721.iost create '["labsym","admin","100"]' --account admin
try "${IW[@]}" call token721.iost issue '["labsym","admin","1","{\"name\":\"n1\"}"]' --account admin
try "${IW[@]}" call token721.iost transfer '["labsym","admin","producer000","1",""]' --account admin

sep "native: domain link claim"
try "${IW[@]}" call domain.iost link '["labdomain","QmTestCid"]' --account admin
try "${IW[@]}" call domain.iost link '["labdomain","QmTestCid"]' --account producer000

sep "native: gas.iost pledge negative"
try "${IW[@]}" call gas.iost pledge '["admin","admin","-100"]' --account admin

sep "native: system.iost setCode on foreign contract (unauthorized)"
try "${IW[@]}" call system.iost setCode '["testc","class X {}"]' --account admin

sep "rpc: storage of published contract"
curl -s -m 5 -X POST 127.0.0.1:30001/getContractStorage -d '{"id":"testc","key":"number","byField":""}' | head -c 400; echo
curl -s -m 5 -X POST 127.0.0.1:30001/getAccount -d '{"name":"admin"}' | head -c 600; echo

sep "node alive?"
if kill -0 "$(cat /tmp/node.pid)" 2>/dev/null; then echo "alive rss=$(awk '/VmRSS/{print $2/1024" MB"}' /proc/$(cat /tmp/node.pid)/status)"; else echo DEAD; tail -20 node.log; fi
sep "vm error lines in node.log"
grep -aiE "panic|fatal|error|out of gas|ram" node.log | tail -25
