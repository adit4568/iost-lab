#!/usr/bin/env bash
# Crash consistency: a tx that iwallet reports as IRREVERSIBLE must survive kill -9 + WAL replay.
# Isolated local chain (127.0.0.1, chain id 1020). No external node touched.
set -u
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"
ADMIN_KEY="K1AqHEnk8Y4PEeY2UzyQJEUUgFhDK21tUGsoG49Mrqgx8n69iMWR91UdDYeAr6tWotNEtdSeNiiqguJwZNVP4sB"
IW=(./bin/iwallet -s 127.0.0.1:30002 --chain_id 1020 --account_dir /tmp/iw --expiration 90)
rm -rf /tmp/iw; mkdir -p /tmp/iw

sep() { echo; echo "===== $* ====="; }
boot() { (./bin/iserver -f /tmp/iserver.yml >> "$1" 2>&1 & echo $! > /tmp/node.pid); }
wait_ready() {
  for _ in $(seq 1 60); do
    if curl -s -m 2 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | grep -q head_block; then return 0; fi
    sleep 2
  done
  return 1
}
head_block() { curl -s -m 5 -X POST 127.0.0.1:30001/getChainInfo -d '{}' | /usr/bin/env python3 -c 'import sys,json;print(json.load(sys.stdin).get("head_block"))' 2>/dev/null; }
bal() { "${IW[@]}" balance producer000 2>&1 | grep -a '"balanceString"' | grep -aoE '[0-9]+\.[0-9]+' | head -1; }

sep "boot"
pkill -f "bin/iserver -f" 2>/dev/null
for _ in $(seq 1 20); do pgrep -f "bin/iserver -f" >/dev/null || break; sleep 1; done
pgrep -f "bin/iserver -f" >/dev/null && { echo "old node still alive, abort"; exit 1; }
rm -rf storage p2p; mkdir -p storage p2p logs
boot crash.log
wait_ready || { echo "FATAL: node never became ready"; tail -30 crash.log; exit 1; }
echo "fresh chain head=$(head_block)"; 
"${IW[@]}" account import admin "$ADMIN_KEY" 2>&1 | tail -1
"${IW[@]}" sys gas-pledge 100 --account admin 2>&1 | tail -1
"${IW[@]}" sys ram-buy 100000 --account admin 2>&1 | tail -1
"${IW[@]}" transfer producer000 1 --account admin 2>&1 | tail -1
BASE=$(bal); echo "base balance producer000: $BASE head=$(head_block)" 

sep "crash loop: 10x (transfer -> irreversible -> kill -9 -> restart -> verify)"
FAIL=0
for i in $(seq 1 10); do
  OUT=$("${IW[@]}" transfer producer000 0.01 --account admin 2>&1)
  if ! echo "$OUT" | grep -q "irreversible"; then echo "[$i] tx NOT irreversible: $(echo "$OUT" | tail -2)"; FAIL=$((FAIL+1)); fi
  H_BEFORE=$(head_block)
  kill -9 "$(cat /tmp/node.pid)"; sleep 2
  boot crash.log
  if ! wait_ready; then echo "[$i] node failed to restart"; FAIL=$((FAIL+1)); tail -20 crash.log; exit 1; fi
  B=$(bal); H_AFTER=$(head_block)
  EXP=$(/usr/bin/env python3 -c "print(f'{1+0.01*$i:.8f}')")
  OK=$(/usr/bin/env python3 -c "print('OK' if abs(float('${B:-0}')-float('$EXP'))<1e-6 else 'MISMATCH')")
  echo "[$i] irreversible=true head_before=$H_BEFORE head_after=$H_AFTER balance=$B expected=$EXP $OK"
  if [ "$OK" != "OK" ]; then FAIL=$((FAIL+1)); fi
done

sep "final state"
echo "balance: $(bal)  head: $(head_block)"
echo "recovery log:"; grep -aiE "recover|panic|corrupt" crash.log | tail -15
echo "FAILURES: $FAIL"
