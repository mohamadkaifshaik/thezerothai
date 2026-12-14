package media

import (
	"github.com/dzeroth/dzeroth/backend/internal/media/ffmpegdecoder"
)

func init() {
	RegisterVideoDecoder(ffmpegdecoder.New())
}
