#!/usr/bin/env bash
# zzdex: dex.iost order-book value-domain probes (negative/zero/huge/self-trade/foreign-cancel)
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwdex --expiration 90)
rm -rf /tmp/iwdex; mkdir -p /tmp/iwdex
sep() { echo; echo "===== $* ====="; }
RPC() { curl -s -m 10 "127.0.0.1:30001/$1"; }
tx() { "${IW[@]}" call "$1" "$2" "$3" --account admin 2>&1 | grep -oE '"statusCode": "[A-Z_]+"|"message": "[^"]{0,100}' | head -3 | tr '\n' ' '; echo; }
bal() { RPC "getTokenBalance/$1/$2/true" | python3 -c "import sys,json;print(json.load(sys.stdin).get('balance'))" 2>/dev/null; }

cat > /tmp/dex.yml <<YML
acc:
  id: producer000
  seckey: "1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageD
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pD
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
    path: logsD
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageD p2pD logsD; mkdir -p storageD p2pD logsD
(./bin/iserver -f /tmp/dex.yml > nodeDEX.log 2>&1 & echo $! > /tmp/nodeDEX.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 300 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 200000 --account admin 2>&1 | tail -1
sleep 2
tx token.iost create '["tdex","admin",1000000,{"decimal":8,"fullName":"DexToken"}]'
sleep 2
tx token.iost issue '["tdex","admin","1000"]'
sleep 2
"${IW[@]}" account create plain000 --account admin --initial_balance 100 --initial_gas_pledge 60 --initial_ram 20000 2>&1 | tail -1
sleep 2
sep "0 initial iost admin=$(bal admin iost) tdex admin=$(bal admin tdex) dex iost=$(bal dex.iost iost) dex tdex=$(bal dex.iost tdex)"

sep "1 place_order normal: sell 10 tdex buy 5 iost -> order id"
OUT=$(tx dex.iost place_order '["tdex","10","iost","5"]'); echo "$OUT"
echo "order id via storage: $(curl -s -m 10 -X POST 127.0.0.1:30001/getContractStorage -d '{"contract":"dex.iost","key":"order_id_cur","by_longest_chain":true}')"
echo "dex balances: iost=$(bal dex.iost iost) tdex=$(bal dex.iost tdex)"

sep "2 place_order NEGATIVE buy_amount -5"
tx dex.iost place_order '["tdex","10","iost","-5"]'
echo "dex balances: iost=$(bal dex.iost iost) tdex=$(bal dex.iost tdex)"

sep "3 place_order ZERO sell_amount 0"
tx dex.iost place_order '["tdex","0","iost","5"]'

sep "4 place_order ZERO buy_amount 0"
tx dex.iost place_order '["tdex","1","iost","0"]'

sep "5 place_order sell amount with 9 decimals 0.000000004 (rounds to 0) / 0.000000019 (rounds?)"
tx dex.iost place_order '["tdex","0.000000004","iost","1"]'
tx dex.iost place_order '["tdex","0.000000019","iost","1"]'

sep "6 place_order huge sell_amount 99999999999999999999"
tx dex.iost place_order '["tdex","99999999999999999999","iost","1"]'

sep "7 place_order unknown buy token nosuch"
tx dex.iost place_order '["tdex","1","nosuch","1"]'

sep "8 place_order self-sell same token tdex/tdex"
tx dex.iost place_order '["tdex","1","tdex","1"]'

sep "9 take_order on order 1 from admin (self)"
tx dex.iost take_order '["1"]'

sep "10 take_order nonexistent 999"
tx dex.iost take_order '["999"]'

sep "11 cancel_order nonexistent"
tx dex.iost cancel_order '["999"]'

sep "12 final balances: iost admin=$(bal admin iost) tdex admin=$(bal admin tdex) dex iost=$(bal dex.iost iost) dex tdex=$(bal dex.iost tdex)"
sep "13 node alive=$(kill -0 $(cat /tmp/nodeDEX.pid) 2>/dev/null && echo yes || echo no)"
tail -5 nodeDEX.log | cut -c1-200
kill "$(cat /tmp/nodeDEX.pid)" 2>/dev/null || true
echo "===== ZZDEX DONE ====="
