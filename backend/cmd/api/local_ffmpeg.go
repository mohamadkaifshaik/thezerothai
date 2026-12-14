//go:build localffmpeg

package main

import (
	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/internal/media/ffmpegdecoder"
)

func registerLocalVideoDecoder() bool {
	media.RegisterVideoDecoder(ffmpegdecoder.New())
	return true
}
