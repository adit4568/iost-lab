#!/usr/bin/env bash
# zzau: auth.iost assignPermission weight out-of-int64 -> Go json.Unmarshal error -> ReadAuth panic
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwAU --expiration 90)
rm -rf /tmp/iwAU; mkdir -p /tmp/iwAU
PIDF=/tmp/nodeAU.pid
sep() { echo; echo "===== $* ====="; }
pid() { cat "$PIDF" 2>/dev/null; }
head_blk() { curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin).get('head_block'))" 2>/dev/null; }

cat > /tmp/au.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageAU
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pAU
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
    path: logsAU
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageAU p2pAU logsAU; mkdir -p storageAU p2pAU logsAU
(./bin/iserver -f /tmp/au.yml > nodeAU.log 2>&1 & echo $! > "$PIDF")
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
sleep 3

authjson() { # id
  curl -s -m 5 -X POST 127.0.0.1:30001/getContractStorage \
    -d "{\"id\":\"auth.iost\",\"key\":\"auth\",\"field\":\"$1\",\"byField\":\"$1\",\"by_longest_chain\":true}" | head -c 600; echo
}

sep "control: assign weight 100 (signers admin@owner)"
OUT=$("${IW[@]}" call auth.iost assignPermission '["admin","active","zzzq",100]' --account admin --signers "admin@owner" --gas_limit 4000000 2>&1); echo "$OUT" | tail -5
sleep 4; echo "alive=$(kill -0 "$(pid)" 2>/dev/null && echo yes || echo no) head=$(head_blk)"
authjson admin

sep "step1: assign weight 9223372036854775807 (max int64)"
OUT=$("${IW[@]}" call auth.iost assignPermission '["admin","active","zzzq2",9223372036854775807]' --account admin --signers "admin@owner" --gas_limit 4000000 2>&1); echo "$OUT" | tail -8
H=$(echo "$OUT" | grep -oE 'The transaction hash is: [A-Za-z0-9]+' | awk '{print $NF}')
sleep 4
echo "alive=$(kill -0 "$(pid)" 2>/dev/null && echo yes || echo no) head=$(head_blk)"
[ -n "${H:-}" ] && curl -s -m 20 "http://127.0.0.1:30001/getTxReceiptByTxHash/$H" | head -c 400; echo
authjson admin

sep "step2: token.iost transfer from admin -> requireAuth(admin,\"transfer\") -> ReadAuth"
OUT=$("${IW[@]}" call token.iost transfer '["iost","admin","producer000","1",""]' --account admin --gas_limit 4000000 2>&1); echo "$OUT" | tail -8
sleep 4
echo "alive=$(kill -0 "$(pid)" 2>/dev/null && echo yes || echo no) head=$(head_blk)"
authjson admin

sep "FINAL alive=$(kill -0 "$(pid)" 2>/dev/null && echo yes || echo no) head=$(head_blk)"
echo "--- node log tail ---"; tail -40 nodeAU.log | cut -c1-300
kill "$(pid)" 2>/dev/null || true
echo "===== ZZAU DONE ====="
