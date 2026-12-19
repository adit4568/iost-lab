#!/usr/bin/env bash
# zzcmp: publish adversarial contract sources -> compile path (V8) edges
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
PROD_KEY="1rANSfcRzr4HkhbUFZ7L1Zp69JZZHiDDq5v7dNSbbEqeU4jxy3fszV4HGiaLQEyqVpS1dKT9g7zCVRxBVzuiUzB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iwCMP --expiration 90)
rm -rf /tmp/iwCMP; mkdir -p /tmp/iwCMP
PIDF=/tmp/nodeCMP.pid
pid() { cat "$PIDF" 2>/dev/null; }
alive() { kill -0 "$(pid)" 2>/dev/null && echo yes || echo no; }
sep() { echo; echo "===== $* ====="; }
headblk() { curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | python3 -c "import sys,json;print(json.load(sys.stdin).get('head_block'))" 2>/dev/null; }

cat > /tmp/cmp.yml <<YML
acc:
  id: producer000
  seckey: "$PROD_KEY"
  algorithm: ed25519
genesis: config/genesis
vm:
  jspath: vm/v8vm/v8/libjs/
  loglevel: ""
db:
  ldbpath: storageCMP
p2p:
  listenaddr: 127.0.0.1:30000
  seednodes: []
  chainid: 1020
  version: 1
  datapath: p2pCMP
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
    path: logsCMP
    level: info
    enable: true
  consolelog:
    level: info
    enable: true
YML
rm -rf storageCMP p2pCMP logsCMP; mkdir -p storageCMP p2pCMP logsCMP
(./bin/iserver -f /tmp/cmp.yml > nodeCMP.log 2>&1 & echo $! > "$PIDF")
for _ in $(seq 1 60); do curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block && break; sleep 2; done
sleep 6
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 200 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 200000 --account admin 2>&1 | tail -1
sleep 3

mkdir -p /tmp/cmpjs
python3 - <<'PY'
import json, os
abi = {"lang":"javascript","version":"1.0.0","abi":[{"name":"go","args":[],"payment":0,"cost_limit":[1,1,1],"price_limit":1}]}
cases = {
 "syntax": "class C { init(){} go(){ return ( ; } }\nmodule.exports = C;\n",
 "unclosed": "class C { init(){} go(){ return 'abc ; } }\nmodule.exports = C;\n",
 "empty": "",
 "noexport": "class C { init(){} go(){ return 1 } }\n",
 "unicode": "class C { init(){} go(){ let \u00e9\u00e0\u00fc = 1; return \u00e9\u00e0\u00fc } }\nmodule.exports = C;\n",
 "deep": "class C { init(){} go(){ return " + "(" * 2000 + "1" + ")" * 2000 + " } }\nmodule.exports = C;\n",
 "huge": "class C { init(){} go(){ return 1 } }\n" + "".join("function f%d_%d(a){ return a+%d }\n" % (i, i*7, i) for i in range(3000)) + "module.exports = C;\n",
 "proto": "class C { init(){} go(){ Object.prototype.polluted = 1; return ({}).polluted } }\nmodule.exports = C;\n",
 "evalf": "class C { init(){} go(){ return (function(){ return this })().constructor.constructor('return 1')() } }\nmodule.exports = C;\n",
 "bigstr": "class C { init(){} go(){ return 'a'.repeat(200000) } }\nmodule.exports = C;\n",
}
for k,v in cases.items():
    d = "/tmp/cmpjs/" + k
    os.makedirs(d, exist_ok=True)
    open(d+"/c.js","w").write(v)
    json.dump(abi, open(d+"/c.js.abi","w"))
PY

sep "compile/publish matrix head=$(headblk) alive=$(alive)"
n=0
for d in /tmp/cmpjs/*; do
  name=$(basename "$d"); n=$((n+1))
  out=$(timeout 120 "${IW[@]}" publish "$d/c.js" "$d/c.js.abi" --account admin 2>&1)
  echo "--- $name: $(echo "$out" | grep -aE 'publish|error|Error|SUCCESS|hash|failed' | tail -2 | tr '\n' ' ' | cut -c1-220)"
  if [ "$(alive)" != "yes" ]; then echo "DEAD_AT $name"; break; fi
done
sep "FINAL n=$n alive=$(alive) head=$(headblk)"
tail -20 nodeCMP.log | cut -c1-220
kill "$(pid)" 2>/dev/null || true
echo "===== ZZCMP DONE ====="
