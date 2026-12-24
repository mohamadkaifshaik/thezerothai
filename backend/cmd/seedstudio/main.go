// Command seedstudio is Dzeroth's local-only founder dashboard for managing starter accounts,
// niche communities, lists, media/video/poll/thread posts, and long-form articles from Microsoft
// Excel (.xlsx) or the built-in Quick Composer. Like opsctl, it runs only on the founder's machine
// (127.0.0.1) and is never deployed.
package main

import (
	"context"
	"flag"
	"fmt"
	"log"
	"net"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"syscall"
	"time"
)

func main() {
	addr := flag.String("addr", "127.0.0.1:4100", "loopback listen address")
	dataDir := flag.String("data-dir", "", "local vault & queue directory (defaults to ../.seedstudio)")
	secretStoreMode := flag.String("secret-store", "os", "secret backend: os (OS keychain, default) or memory (ephemeral RAM only, for headless CI/emulator tests)")
	flag.Parse()

	if !isLoopbackAddr(*addr) {
		log.Fatalf("seedstudio refuses non-loopback address %q; bind to 127.0.0.1 or localhost only", *addr)
	}

	dir := *dataDir
	if dir == "" {
		// Default to repo root .seedstudio when invoked from backend/ or repo root.
		if _, err := os.Stat("go.mod"); err == nil {
			dir = filepath.Join("..", ".seedstudio")
		} else {
			dir = ".seedstudio"
		}
	}

	var secrets SecretStore
	switch *secretStoreMode {
	case "os":
		secrets = NewOSKeyringStore()
	case "memory":
		log.Println("WARNING: using ephemeral in-memory secret store; secrets will not persist across restarts")
		secrets = NewMemorySecretStore()
	default:
		log.Fatalf("unknown -secret-store %q (want os or memory)", *secretStoreMode)
	}

	vault, err := OpenVaultWithSecrets(dir, secrets)
	if err != nil {
		log.Fatalf("open vault: %v", err)
	}
	queue, err := OpenDripQueue(dir)
	if err != nil {
		log.Fatalf("open queue: %v", err)
	}

	authMgr := NewAuthManager(vault)
	runner := NewRunner(vault, authMgr, queue)
	srv := NewServer(vault, authMgr, queue, runner)

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	// Prod items wait until prod writes are unlocked in this session (srv.QueueEnv).
	queue.StartWorker(ctx, srv.QueueEnv, func(env EnvName, key string) bool {
		acc, ok := vault.GetAccount(env, key)
		return ok && acc.Paused
	})

	httpSrv := &http.Server{
		Addr:              *addr,
		Handler:           srv.Handler(),
		ReadHeaderTimeout: 10 * time.Second,
	}

	go func() {
		<-ctx.Done()
		shutCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = httpSrv.Shutdown(shutCtx)
	}()

	fmt.Printf("Dzeroth Seed Studio running at http://%s/#token=%s\n", *addr, srv.SessionToken())
	fmt.Printf("Local state directory: %s (git-ignored; passwords & App Check debug tokens stored in OS keychain)\n", dir)
	if err := httpSrv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
		log.Fatalf("server error: %v", err)
	}
}

func isLoopbackAddr(addr string) bool {
	host, _, err := net.SplitHostPort(addr)
	if err != nil {
		return false
	}
	if host == "localhost" {
		return true
	}
	ip := net.ParseIP(host)
	return ip != nil && ip.IsLoopback()
}
