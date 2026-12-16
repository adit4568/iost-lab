#!/usr/bin/env bash
# Debug server surface probe. Config binds it to 0.0.0.0:30003 (production sample value we are testing).
D=http://127.0.0.1:30003
echo "== debug endpoints, no auth =="
for p in "/debug/p2p/neighbors/" "/debug/blockcache/" "/debug/blockchain/?range=0-5" "/debug/blockchain/" "/debug/setloglevel/?level=debug" "/debug/setloglevel/" "/debug/pprof/" "/debug/pprof/goroutine?debug=1" "/debug/pprof/heap?debug=0" "/metrics"; do
  code=$(curl -s -m 8 -o /tmp/db.$$ -w '%{http_code}' "$D$p")
  maybe=$(grep -ciE 'page allocation|page profile' /tmp/db.$$ || true)
  printf '%-42s %s  bytes=%s  ' "$p" "$code" "$(wc -c < /tmp/db.$$)"
  head -c 220 /tmp/db.$$ | tr '\n' ' '
  echo
done
echo "== log level state change without auth =="
curl -s -m 5 "$D/debug/setloglevel/?level=trace"; echo
curl -s -m 5 "$D/debug/setloglevel/?level=info"; echo
echo "== whether the debug port is reachable on the host IP (simulates a node with 0.0.0.0 binding) =="
IP=$(hostname -I | awk '{print $1}')
curl -s -m 5 -o /dev/null -w "host-ip %{http_code}\n" "http://$IP:30003/debug/p2p/neighbors/"
