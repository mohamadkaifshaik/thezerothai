package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/objstore"
)

// mediaScreenCommand is the first argument that runs this binary as the media-screen service instead of the API: the
// same image, deployed as a second, private Cloud Run service with this argument (plan 2026-12-10). It builds GIF and
// video contact sheets for the API (media.NewSheetHandler) and reads only the private upload bucket. No Firestore, no
// Vision, no user ids.
const mediaScreenCommand = "media-screen"

// mediaScreenConfig is the service's whole environment.
type mediaScreenConfig struct {
	port, projectID, uploadBucket string
}

func loadMediaScreenConfig(getenv func(string) string) (mediaScreenConfig, error) {
	c := mediaScreenConfig{port: getenv("PORT"), projectID: getenv("GOOGLE_CLOUD_PROJECT"), uploadBucket: getenv("MEDIA_UPLOAD_BUCKET")}
	if c.port == "" {
		c.port = "8080"
	}
	if c.uploadBucket == "" {
		return c, errors.New("media-screen: MEDIA_UPLOAD_BUCKET is required")
	}
	return c, nil
}

// runMediaScreen compiles the ffmpeg module BEFORE it listens, so Cloud Run's default startup probe (the port accepting
// connections) passes only on an instance that can build a video sheet at once: no request waits on the compile.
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
		Handler:           media.NewSheetHandler(&media.Buckets{Upload: upload}, log),
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       30 * time.Second,
		WriteTimeout:      35 * time.Second,
		MaxHeaderBytes:    64 << 10,
		IdleTimeout:       120 * time.Second,
	}
	errCh := make(chan error, 1)
	go func() {
		log.Info("listening", "port", c.port, "mode", mediaScreenCommand)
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

// isMediaScreen reports whether args ask for the media-screen service.
func isMediaScreen(args []string) bool {
	return len(args) > 1 && args[1] == mediaScreenCommand
}
