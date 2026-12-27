// Command media-screen is the private Cloud Run service that builds GIF and video contact sheets
// for the API (MEDIA_SCREEN_MODE=remote). Splitting it from cmd/api keeps the 19.38 MB embedded
// FFmpeg WASM module and wazero runtime out of cmd/api, and keeps the 25 monolith modules out of
// media-screen.
package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/internal/media/ffmpegdecoder"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/buildinfo"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/objstore"
)

type mediaScreenConfig struct {
	port, projectID, uploadBucket string
}

func loadMediaScreenConfig(getenv func(string) string) (mediaScreenConfig, error) {
	c := mediaScreenConfig{
		port:         getenv("PORT"),
		projectID:    getenv("GOOGLE_CLOUD_PROJECT"),
		uploadBucket: getenv("MEDIA_UPLOAD_BUCKET"),
	}
	if c.port == "" {
		c.port = "8080"
	}
	if c.uploadBucket == "" {
		return c, errors.New("media-screen: MEDIA_UPLOAD_BUCKET is required")
	}
	// Cloud Run sets K_SERVICE. There the service fails closed as config.Load does for the API: an emulator host would send
	// its reads elsewhere, and without a project its log lines would name none.
	if getenv("K_SERVICE") != "" {
		if getenv("STORAGE_EMULATOR_HOST") != "" {
			return c, errors.New("media-screen: STORAGE_EMULATOR_HOST must not be set on Cloud Run")
		}
		if c.projectID == "" {
			return c, errors.New("media-screen: GOOGLE_CLOUD_PROJECT is required on Cloud Run")
		}
	}
	return c, nil
}

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	c, err := loadMediaScreenConfig(os.Getenv)
	if err != nil {
		fmt.Fprintln(os.Stderr, err.Error())
		os.Exit(1)
	}
	log := logger.New(c.projectID)
	slog.SetDefault(log)
	log.Info("starting", buildinfo.Attrs()...)

	media.RegisterVideoDecoder(ffmpegdecoder.New())
	if err := runMediaScreen(ctx, c, log); err != nil {
		log.Error("fatal", "error", err.Error())
		os.Exit(1)
	}
}

// runMediaScreen compiles the ffmpeg module BEFORE it listens, so Cloud Run's default startup probe
// passes only on an instance that can build a video sheet at once: no request waits on the compile.
func runMediaScreen(ctx context.Context, c mediaScreenConfig, log *slog.Logger) error {
	took, err := media.WarmVideoDecoder()
	if err != nil {
		return fmt.Errorf("media-screen: video decoder: %w", err)
	}
	log.Info("video_decoder_warm", "took_ms", took.Milliseconds())
	upload, err := objstore.New(c.uploadBucket)
	if err != nil {
		return err
	}
	srv := &http.Server{
		Addr:              ":" + c.port,
		Handler:           logger.TraceMiddleware(c.projectID, media.NewSheetHandler(&media.Buckets{Upload: upload}, log)),
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       30 * time.Second,
		WriteTimeout:      35 * time.Second,
		MaxHeaderBytes:    64 << 10,
		IdleTimeout:       120 * time.Second,
	}
	errCh := make(chan error, 1)
	go func() {
		log.Info("listening", "port", c.port, "mode", "media-screen")
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errCh <- err
			return
		}
		errCh <- nil
	}()
	select {
	case <-ctx.Done():
	case err := <-errCh:
		if err != nil {
			return fmt.Errorf("listen: %w", err)
		}
	}
	shCtx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	return srv.Shutdown(shCtx)
}
