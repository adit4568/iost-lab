#!/usr/bin/env bash
# zzram: ram.iost + exchange.iost value-domain probes (float/negative/huge/lend/create)
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwram --expiration 90)
rm -rf /tmp/iwram; mkdir -p /tmp/iwram
sep() { echo; echo "===== $* ====="; }
RPC() { curl -s -m 10 "127.0.0.1:30001/$1"; }
RAMINFO() { curl -s -m 10 -X POST 127.0.0.1:30001/getRAMInfo -d '{}' | python3 -c "import sys,json;d=json.load(sys.stdin);print('used',d.get('used_ram'),'avail',d.get('available_ram'),'total',d.get('total_ram'),'buy',round(d.get('buy_price',0),8),'sell',round(d.get('sell_price',0),8))" 2>/dev/null; }
BAL() { RPC "getTokenBalance/$1/iost/true" | python3 -c "import sys,json;print(json.load(sys.stdin).get('balance'))" 2>/dev/null; }
tx() { local out; out=$("${IW[@]}" call "$1" "$2" "$3" --account admin --gas_limit 300000 2>&1); echo "$out" | tr '\n' ' ' | tail -c 350; echo; }

cat > /tmp/ram.yml <<YML
acc:
  id: producer000
  seckey: "1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageRAM
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pRAM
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
    path: logsRAM
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageRAM p2pRAM logsRAM; mkdir -p storageRAM p2pRAM logsRAM
(./bin/iserver -f /tmp/ram.yml > nodeRAM.log 2>&1 & echo $! > /tmp/nodeRAM.pid)
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 300 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 200000 --account admin 2>&1 | tail -1
sleep 2
"${IW[@]}" account create plain000 --account admin --initial_balance 100 --initial_gas_pledge 60 --initial_ram 20000 2>&1 | tail -1
sleep 2
sep "0 init ram=$(RAMINFO) iost admin=$(BAL admin) plain=$(BAL plain000)"

sep "1 buy 10 bytes (min)"
tx ram.iost buy '["admin","admin",10]'; echo "ram=$(RAMINFO) iost admin=$(BAL admin)"

sep "2 buy 9 bytes (below min)"
tx ram.iost buy '["admin","admin",9]'

sep "3 buy 10.5 bytes (float)"
tx ram.iost buy '["admin","admin",10.5]'; echo "ram=$(RAMINFO)"

sep "4 buy 1e18 bytes"
tx ram.iost buy '["admin","admin",1000000000000000000]'

sep "5 buy negative -5"
tx ram.iost buy '["admin","admin",-5]'

sep "6 buy 100 bytes for plain000 (payer admin)"
tx ram.iost buy '["admin","plain000",100]'; echo "ram=$(RAMINFO)"

sep "7 sell 10 bytes admin -> admin"
tx ram.iost sell '["admin","admin",10]'; echo "ram=$(RAMINFO) iost admin=$(BAL admin)"

sep "8 sell 5 bytes (below min)"
tx ram.iost sell '["admin","admin",5]'

sep "9 sell 10.5 bytes (float)"
tx ram.iost sell '["admin","admin",10.5]'; echo "ram=$(RAMINFO)"

sep "10 lend 10 bytes admin -> plain000"
tx ram.iost lend '["admin","plain000",10]'; echo "ram=$(RAMINFO)"

sep "11 sell more than own RAM (99999999)"
tx ram.iost sell '["admin","admin",99999999]'

sep "12 exchange.iost transfer 10 iost admin -> plain000"
tx exchange.iost transfer '["iost","plain000","10",""]'; echo "iost admin=$(BAL admin) plain=$(BAL plain000)"

sep "13 exchange.iost transfer to nonexistent account ghost999"
tx exchange.iost transfer '["iost","ghost999","1",""]'

sep "14 exchange.iost transfer amount 99.99 < min100 to empty to"
tx exchange.iost transfer '["iost","","99.99","create:newuser:abc:def"]'

sep "15 exchange.iost transfer empty to, bad memo (not create:)"
tx exchange.iost transfer '["iost","","100","hello"]'

sep "16 exchange.iost transfer empty to, create with bogus keys"
tx exchange.iost transfer '["iost","","100","create:newuser:abc:def"]'

sep "17 exchange.iost transfer negative amount"
tx exchange.iost transfer '["iost","plain000","-5",""]'

sep "18 exchange.iost transfer non-iost token to empty to"
tx exchange.iost transfer '["tokens","","150","create:newuser:abc:def"]'

sep "19 final ram=$(RAMINFO) iost admin=$(BAL admin) plain=$(BAL plain000) alive=$(kill -0 $(cat /tmp/nodeRAM.pid) 2>/dev/null && echo yes || echo no)"
tail -5 nodeRAM.log | cut -c1-200
kill "$(cat /tmp/nodeRAM.pid)" 2>/dev/null || true
echo "===== ZZRAM DONE ====="
