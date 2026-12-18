#!/usr/bin/env bash
# Deep round: protobuf per-field fuzz targets (synchro + existing decode fuzzers).
set -u
export CGO_ENABLED=1
export CGO_CFLAGS="-I$PWD/vm/v8vm/v8/include/_linux_amd64"
export CGO_LDFLAGS="-L$PWD/vm/v8vm/v8/libv8/_linux_amd64 -Wl,-rpath,$PWD/vm/v8vm/v8/libv8/_linux_amd64"
export LD_LIBRARY_PATH="$PWD/vm/v8vm/v8/libv8/_linux_amd64"

run() {
  pkg="$1"; target="$2"; secs="$3"
  echo
  echo "===== FUZZ $pkg $target (${secs}s) ====="
  go test "./$pkg/" -run='^$' -fuzz="^${target}\$" -fuzztime="${secs}s" 2>&1 | tail -25
}

run consensus/synchro FuzzBlockHashQueryPB 40
run consensus/synchro FuzzSyncHeightPB 40
run consensus/synchro FuzzBlockHashResponsePB 40
run core/tx FuzzTxDecode 60
run core/block FuzzBlockDecode 60
run p2p FuzzParseP2PMessage 60
run vm FuzzUnmarshalArgs 40
echo
echo "===== ALL FUZZ TARGETS DONE ====="
