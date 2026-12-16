#!/usr/bin/env bash
# Unauthenticated probe of every grpc-gateway method on a locally started node.
GW=http://127.0.0.1:30001
probe() {
  local path="$1"; local body="$2"
  local out code
  out=$(curl -s -m 10 -o /tmp/body.$$ -w '%{http_code}' -X POST "$GW$path" -H 'Content-Type: application/json' -d "$body" 2>&1)
  code="$out"
  printf '%-38s %s  ' "$path" "$code"
  head -c 400 /tmp/body.$$ | tr '\n' ' '
  echo
}
echo "== node info / chain =="
probe /getNodeInfo '{}'
probe /getChainInfo '{}'
probe /getGasRatio '{}'
probe /getRAMInfo '{}'
echo "== account/state =="
probe /getAccount '{"id":"admin"}'
probe /getTokenBalance '{"id":"admin","token":"iost"}'
probe /getTokenInfo '{"token":"iost"}'
probe /getContract '{"id":"token.iost"}'
probe /getContractStorage '{"id":"token.iost","key":"totalSupply","byLongestChain":true}'
probe /getBatchContractStorage '{"id":"token.iost","keyFields":[{"key":"totalSupply"}],"byLongestChain":true}'
probe /getContractStorageFields '{"id":"token.iost","key":"totalSupply","byLongestChain":true}'
probe /listContractStorage '{"id":"token.iost","limit":10}'
probe /getCandidateBonus '{"id":"producer000"}'
probe /getVoterBonus '{"id":"producer000"}'
probe /getProducerVoteInfo '{"id":"producer000"}'
probe /getContractVote '{"id":"vote.iost"}'
echo "== blocks/tx =="
probe /getBlockByNumber '{"number":1,"complete":true}'
probe /getBlockByHash '{"hash":"abc"}'
probe /getBlockHeaderByRange '{"start":0,"end":5}'
probe /getRawBlockByNumber '{"number":1}'
probe /getBlockTxsByContract '{"id":"token.iost","start":0,"end":5}'
probe /getTxByHash '{"hash":"abc"}'
probe /getTxReceiptByTxHash '{"txHash":"abc"}'
echo "== tx execution (trytx/exectx enabled in this test config) =="
probe /execTx '{"tx":{"actions":[{"contract":"token.iost","actionName":"transfer","data":"[]"}]}}'
probe /sendTransaction '{"tx":{}}'
echo "== subscribe (expects stream; short timeout) =="
curl -s -m 5 -o /tmp/sub.$$ -w 'subscribe %{http_code} ' -X POST "$GW/subscribe" -H 'Content-Type: application/json' -d '{"topics":["close"]}' ; head -c 200 /tmp/sub.$$; echo
echo "== cross-origin check =="
curl -s -m 5 -D - -o /dev/null -X OPTIONS "$GW/getNodeInfo" -H 'Origin: https://evil.example' -H 'Access-Control-Request-Method: POST' | head -8
