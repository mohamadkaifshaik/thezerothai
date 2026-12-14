// Package ffmpegdecoder wraps the embedded FFmpeg/FFprobe WebAssembly module and wazero runtime.
// It lives in its own package so binaries that delegate media screening remotely (cmd/api with
// MEDIA_SCREEN_MODE=remote) do not import go-ffmpreg/embed, avoiding both the ~12-16 MB binary bloat
// and embed.init()'s eager 19.38 MB gunzip on cold start.
package ffmpegdecoder

import (
	"bytes"
	"context"
	"errors"
	"sync"
	"time"

	"codeberg.org/gruf/go-ffmpreg/embed"
	"codeberg.org/gruf/go-ffmpreg/wasm"
	"github.com/tetratelabs/wazero"
)

// maxVideoStdoutBytes caps the host memory one FFmpeg/FFprobe WASM invocation can allocate via stdout.
const maxVideoStdoutBytes = 8 << 20

var (
	errVideoStdoutLimit = errors.New("ffmpegdecoder: stdout exceeded limit")
	// ErrDecode indicates FFmpeg/FFprobe failed or exceeded its stdout budget.
	ErrDecode = errors.New("ffmpegdecoder: decode failed")
)

type limitedBuffer struct {
	buf      bytes.Buffer
	limit    int
	exceeded bool
}

func (l *limitedBuffer) Write(p []byte) (int, error) {
	if l.buf.Len()+len(p) > l.limit {
		l.exceeded = true
		return 0, errVideoStdoutLimit
	}
	return l.buf.Write(p)
}

type compiled struct {
	runtime wazero.Runtime
	module  wazero.CompiledModule
}

var loadCompiled = sync.OnceValues(func() (*compiled, error) {
	ctx := context.Background()
	rt, err := wasm.NewRuntime(ctx, wazero.NewRuntimeConfig().WithMemoryLimitPages(2048).WithCloseOnContextDone(true))
	if err != nil {
		return nil, err
	}
	module, err := rt.CompileModule(ctx, embed.B())
	if err != nil {
		_ = rt.Close(ctx)
		return nil, err
	}
	embed.Free()
	return &compiled{runtime: rt, module: module}, nil
})

// Decoder compiles the embedded FFmpeg WASM module on first use and executes FFmpeg/FFprobe commands
// inside a bounded wazero sandbox.
type Decoder struct{}

// New returns a Decoder backed by the process-wide compiled FFmpeg WASM module.
func New() *Decoder { return &Decoder{} }

// Warm compiles the embedded FFmpeg module now so the first video request does not pay the compile time.
func (d *Decoder) Warm() (time.Duration, error) {
	start := time.Now()
	_, err := loadCompiled()
	return time.Since(start), err
}

// Free releases the embedded WASM bytes if they will never be compiled in this process.
func (d *Decoder) Free() {
	embed.Free()
}

// Run executes name ("ffmpeg" or "ffprobe") with args against a read-only mount of dir at "/".
func (d *Decoder) Run(ctx context.Context, dir, name string, args ...string) ([]byte, error) {
	c, err := loadCompiled()
	if err != nil {
		return nil, err
	}
	out := &limitedBuffer{limit: maxVideoStdoutBytes}
	rc, err := wasm.Run(ctx, c.runtime, c.module, wasm.Args{
		Name:   name,
		Args:   args,
		Stdout: out,
		Config: func(cfg wazero.ModuleConfig) wazero.ModuleConfig {
			return cfg.WithFSConfig(wazero.NewFSConfig().WithReadOnlyDirMount(dir, "/"))
		},
	})
	if out.exceeded {
		return nil, ErrDecode
	}
	if ctx.Err() != nil {
		return nil, ctx.Err()
	}
	if err != nil || rc != 0 {
		return nil, ErrDecode
	}
	return out.buf.Bytes(), nil
}
