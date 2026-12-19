#!/usr/bin/env bash
# zzgw: grpc-gateway HTTP payload fuzz (post-R182 lane 5) -- correct verbs (POST for range/storage/list)
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
GW=http://127.0.0.1:30001
PIDF=/tmp/nodeGW.pid
pid() { cat "$PIDF" 2>/dev/null; }
alive() { kill -0 "$(pid)" 2>/dev/null && echo yes || echo no; }
head_blk() { curl -s -m 5 -X POST $GW/getChainInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin).get('head_block'))" 2>/dev/null; }

cat > /tmp/gw.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageGW
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pGW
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
    path: logsGW
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageGW p2pGW logsGW; mkdir -p storageGW p2pGW logsGW
(./bin/iserver -f /tmp/gw.yml > nodeGW.log 2>&1 & echo $! > "$PIDF")
for _ in $(seq 1 60); do curl -s -m 2 -X POST $GW/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6

hit() { # label method path [data]
  local label=$1 m=$2 p=$3 d=${4:-}
  local code body
  if [ -n "$d" ]; then
    code=$(curl -s -m 20 -o /tmp/gwb -w '%{http_code}' -X "$m" -H 'Content-Type: application/json' --data-binary "$d" "$GW$p")
  else
    code=$(curl -s -m 20 -o /tmp/gwb -w '%{http_code}' -X "$m" "$GW$p")
  fi
  body=$(head -c 150 /tmp/gwb | tr '\n' ' ')
  echo "[$label] $m $p $d -> $code | $body | alive=$(alive)"
}

echo "===== baseline ====="
hit base GET /getChainInfo
echo "===== getBlockHeaderByRange (POST) ====="
hit r_ok POST /getBlockHeaderByRange '{"start":"1","end":"5"}'
hit r_neg POST /getBlockHeaderByRange '{"start":"-1","end":"-1"}'
hit r_big POST /getBlockHeaderByRange '{"start":"0","end":"9223372036854775807"}'
hit r_huge POST /getBlockHeaderByRange '{"start":"0","end":"18446744073709551615"}'
hit r_num POST /getBlockHeaderByRange '{"start":0,"end":9223372036854775807}'
hit r_str POST /getBlockHeaderByRange '{"start":"abc","end":"abc"}'
hit r_null POST /getBlockHeaderByRange '{"start":null,"end":null}'
hit r_rev POST /getBlockHeaderByRange '{"start":"100000","end":"1"}'
hit r_unknown POST /getBlockHeaderByRange '{"start":"1","zzz":true}'
echo "===== listContractStorage (POST) ====="
hit lc_ok POST /listContractStorage '{"id":"auth.iost","limit":"5"}'
hit lc_neg POST /listContractStorage '{"id":"auth.iost","limit":"-1"}'
hit lc_neg5 POST /listContractStorage '{"id":"auth.iost","limit":"-5","by_longest_chain":true}'
hit lc_101 POST /listContractStorage '{"id":"auth.iost","limit":"101"}'
hit lc_max POST /listContractStorage '{"id":"auth.iost","limit":"9223372036854775807"}'
hit lc_min POST /listContractStorage '{"id":"auth.iost","limit":"-9223372036854775808"}'
hit lc_bool POST /listContractStorage '{"id":"auth.iost","by_longest_chain":"notabool"}'
hit lc_enum POST /listContractStorage '{"id":"auth.iost","storageType":99}'
hit lc_null POST /listContractStorage '{"id":"auth.iost","from":null,"to":null,"prefix":null}'
hit lc_bin POST /listContractStorage '{"id":"auth.iost","prefix":"\u0000","from":"\uffff","to":"\u0000"}'
hit lc_empty POST /listContractStorage '{}'
echo "===== getBlockTxsByContract (POST) ====="
hit tbc_neg POST /getBlockTxsByContract '{"from_block":"-1","to_block":"9223372036854775807"}'
hit tbc_rev POST /getBlockTxsByContract '{"from_block":"1000","to_block":"1"}'
hit tbc_big POST /getBlockTxsByContract '{"from_block":"0","to_block":"9223372036854775807"}'
hit tbc_null POST /getBlockTxsByContract '{"from_block":null,"contract":null}'
hit tbc_all POST /getBlockTxsByContract '{"from_block":"0","to_block":"9223372036854775807","contract":"","action_name":""}'
echo "===== getContractStorageFields (POST) ====="
hit csf_null POST /getContractStorageFields '{"id":null,"key":null}'
hit csf_big POST /getContractStorageFields '{"id":"auth.iost","key":"auth"}'
hit csf_weird POST /getContractStorageFields '{"id":"auth.iost","key":"../.."}'
echo "===== getContractStorage (POST) ====="
hit cs_null POST /getContractStorage '{"id":null,"key":null,"field":null}'
hit cs_bin POST /getContractStorage '{"id":"auth.iost","key":"auth","field":"\u0000\u0001"}'
echo "===== getBatchContractStorage (POST) ====="
hit bcs_big POST /getBatchContractStorage '{"id":"auth.iost","keys":["a","b"]}'
hit bcs_null POST /getBatchContractStorage '{"id":null,"keys":null}'
hit bcs_arr POST /getBatchContractStorage '{"id":"auth.iost","keys":[],"from":"","to":""}'
echo "===== getBlockByNumber paths ====="
hit bn_str GET '/getBlockByNumber/abc/false'
hit bn_neg GET '/getBlockByNumber/-1/false'
hit bn_big GET '/getBlockByNumber/9223372036854775807/true'
hit bn_over GET '/getBlockByNumber/18446744073709551615/true'
hit rawbn GET '/getRawBlockByNumber/-1/true'
echo "===== hash paths ====="
hit hash_bad GET '/getTxByHash/%20'
hit hash_long GET "/getTxByHash/$(python3 -c 'print("A"*2000)')"
hit hash_bin GET '/getTxByHash/AA%00BB'
echo "===== sendTx malformed ====="
hit send_garbage POST /sendTx 'notjson'
hit send_arr POST /sendTx '[]'
hit send_null POST /sendTx '{"actions":null}'
hit send_big POST /sendTx '{"gas_limit":"9223372036854775807","gas_ratio":"9223372036854775807","time":"1","expiration":"2"}'
hit exec_garbage POST /execTx 'notjson'
echo "===== FINAL alive=$(alive) head=$(head_blk) ====="
grep -a "panic\|goroutine" nodeGW.log | tail -5 | cut -c1-200
kill "$(pid)" 2>/dev/null || true
echo "===== ZZGW2 DONE ====="
