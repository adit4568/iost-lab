package main

// Probe for the remaining-surface lead: debug HTTP server + pprof on the same mux.
// Run: GOARCH=arm64 CGO_ENABLED=0 go test ./cmd/iserver -run TestDebugServerExposesPprof -v

import (
	"io"
	"net/http"
	"testing"
	"time"

	"github.com/iost-official/go-iost/v3/common"
	"github.com/iost-official/go-iost/v3/iserver"
)

func TestDebugServerExposesPprof(t *testing.T) {
	ds := iserver.NewDebugServer(&common.DebugConfig{ListenAddr: "127.0.0.1:30019"}, nil, nil, nil)
	if err := ds.Start(); err != nil {
		t.Fatal(err)
	}
	defer ds.Stop()
	time.Sleep(300 * time.Millisecond)
	for _, path := range []string{
		"/debug/setloglevel/?level=error",
		"/debug/pprof/",
		"/debug/pprof/goroutine?debug=1",
	} {
		resp, err := http.Get("http://127.0.0.1:30019" + path)
		if err != nil {
			t.Logf("%s -> error %v", path, err)
			continue
		}
		b, _ := io.ReadAll(resp.Body)
		resp.Body.Close()
		t.Logf("%s -> HTTP %d, %d bytes, first: %.60q", path, resp.StatusCode, len(b), string(b))
	}
}
