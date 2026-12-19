#!/usr/bin/env bash
# zzgw: grpc-gateway HTTP payload fuzz (post-R182 lane 5)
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
  local out code body
  if [ -n "$d" ]; then
    out=$(curl -s -m 15 -o /tmp/gwb -w '%{http_code}' -X "$m" -H 'Content-Type: application/json' --data-binary "$d" "$GW$p")
  else
    out=$(curl -s -m 15 -o /tmp/gwb -w '%{http_code}' -X "$m" "$GW$p")
  fi
  code=$out
  body=$(head -c 160 /tmp/gwb | tr '\n' ' ')
  echo "[$label] $m $p -> $code | $body | alive=$(alive)"
}

echo "===== baseline ====="
hit base GET /getChainInfo
hit base_post POST /getChainInfo '{}'
echo "===== protojson edges ====="
hit unknown POST /getChainInfo '{"zzz":1}'
hit null POST /getChainInfo '{"block":null}'
hit wrongtype POST /getChainInfo '{"block":"x"}'
hit bigint POST /getChainInfo '{"block":9223372036854775808}'
hit arr POST /getChainInfo '[]'
hit garbage POST /getChainInfo 'notjson'
hit proto_name POST /getChainInfo '{"block_hash":"x"}'
echo "===== range params (int64) ====="
hit r_neg GET '/getBlockHeaderByRange?start=-1&end=-1'
hit r_big GET '/getBlockHeaderByRange?start=0&end=9223372036854775807'
hit r_huge2 GET '/getBlockHeaderByRange?start=0&end=18446744073709551615'
hit r_str GET '/getBlockHeaderByRange?start=abc&end=abc'
hit r_repeat GET '/getBlockHeaderByRange?start=1&start=2&end=3'
hit r_missing GET '/getBlockHeaderByRange'
hit r_rev GET '/getBlockHeaderByRange?start=100000&end=1'
echo "===== listContractStorage ====="
hit lc_neg GET '/listContractStorage?id=auth.iost&limit=-1'
hit lc_neg5 GET '/listContractStorage?id=auth.iost&limit=-5&by_longest_chain=true'
hit lc_101 GET '/listContractStorage?id=auth.iost&limit=101'
hit lc_max GET '/listContractStorage?id=auth.iost&limit=9223372036854775807'
hit lc_str GET '/listContractStorage?id=auth.iost&limit=abc'
hit lc_bool GET '/listContractStorage?id=auth.iost&by_longest_chain=notabool'
hit lc_enum GET '/listContractStorage?id=auth.iost&storageType=99'
hit lc_prefix GET '/listContractStorage?id=auth.iost&prefix=%00&from=%ff&to=%00'
echo "===== block by number / hash ====="
hit bn_str GET '/getBlockByNumber/abc/false'
hit bn_neg GET '/getBlockByNumber/-1/false'
hit bn_big GET '/getBlockByNumber/9223372036854775807/true'
hit hash_bad GET '/getTxByHash/%20'
hit hash_long GET "/getTxByHash/$(python3 -c 'print("A"*2000)')"
echo "===== txs by contract ====="
hit tbc_neg GET '/getBlockTxsByContract?from_block=-1&to_block=9223372036854775807'
hit tbc_rev GET '/getBlockTxsByContract?from_block=1000&to_block=1'
hit tbc_big GET '/getBlockTxsByContract?from_block=0&to_block=9223372036854775807'
hit tbc_fixed GET '/getBlockTxsByContract?fromBlock=1&toBlock=2&contract=auth.iost'
echo "===== batch storage ====="
hit bcs_big POST /getBatchContractStorage '{"id":"auth.iost","keys":["a","b"]}'
hit bcs_null POST /getBatchContractStorage '{"id":null,"keys":null}'
hit bcs_huge POST /getBatchContractStorage '{"id":"auth.iost","keys":["x"],"limit":9223372036854775807}'
echo "===== subscribe (stream; 3s max) ====="
curl -s -m 3 -o /tmp/gws -w '[sub] code=%{http_code}\n' "$GW/subscribe?topics=a&topics=b" || true
head -c 200 /tmp/gws 2>/dev/null; echo
echo "===== FINAL alive=$(alive) head=$(head_blk) ====="
grep -a "panic\|goroutine" nodeGW.log | tail -5 | cut -c1-200
kill "$(pid)" 2>/dev/null || true
echo "===== ZZGW DONE ====="
