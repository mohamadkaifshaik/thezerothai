//go:build pprof

package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"net/http/pprof"
	"os"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
)

// Built only with -tags=pprof, for local profiling (audit Milestone 2, fast-anything's "profile first"):
//
//	cd backend && ENV=local PPROF_ADDR=localhost:6060 go run -tags=pprof ./cmd/api
//	go tool pprof -http=: 'http://localhost:6060/debug/pprof/profile?seconds=30'   # while a k6 scenario runs
//
// It refuses to start outside ENV=local and listens on localhost only, never on the API's port.
func init() {
	startProfiler = func(ctx context.Context, cfg config.Config, log *slog.Logger) {
		if cfg.Env != "local" {
			log.Warn("pprof: built in, but ENV is not local; not started")
			return
		}
		addr := os.Getenv("PPROF_ADDR")
		if addr == "" {
			addr = "localhost:6060"
		}
		m := http.NewServeMux()
		m.HandleFunc("/debug/pprof/", pprof.Index)
		m.HandleFunc("/debug/pprof/cmdline", pprof.Cmdline)
		m.HandleFunc("/debug/pprof/profile", pprof.Profile)
		m.HandleFunc("/debug/pprof/symbol", pprof.Symbol)
		m.HandleFunc("/debug/pprof/trace", pprof.Trace)
		srv := &http.Server{Addr: addr, Handler: m, ReadHeaderTimeout: 5 * time.Second}
		go func() {
			log.Info("pprof listening", "addr", addr)
			if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
				log.Warn("pprof stopped", "error", err.Error())
			}
		}()
		go func() {
			<-ctx.Done()
			_ = srv.Close()
		}()
	}
}
