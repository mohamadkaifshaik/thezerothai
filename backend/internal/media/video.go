package media

import (
	"bytes"
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"image"
	"image/draw"
	"image/jpeg"
	"math"

	"slices"
	"strconv"
	"strings"
	"sync"
	"time"
)

// ErrVideoDecoderUnavailable is returned when local video decoding is requested in a binary built
// without an embedded FFmpeg decoder (use MEDIA_SCREEN_MODE=remote or build with -tags=localffmpeg).
var ErrVideoDecoderUnavailable = errors.New("media: local video decoder not registered")

// VideoDecoder runs FFmpeg/FFprobe commands in a sandboxed runtime. Implemented by
// internal/media/ffmpegdecoder so cmd/api does not link go-ffmpreg/embed or wazero in remote mode.
type VideoDecoder interface {
	Warm() (time.Duration, error)
	Run(ctx context.Context, dir, name string, args ...string) ([]byte, error)
	Free()
}

var (
	videoDecoderMu sync.RWMutex
	activeDecoder  VideoDecoder
)

// RegisterVideoDecoder installs the process-wide local video decoder.
func RegisterVideoDecoder(d VideoDecoder) {
	videoDecoderMu.Lock()
	activeDecoder = d
	videoDecoderMu.Unlock()
}

func currentVideoDecoder() VideoDecoder {
	videoDecoderMu.RLock()
	d := activeDecoder
	videoDecoderMu.RUnlock()
	return d
}

// WarmVideoDecoder compiles the ffmpeg module now. Compiling it takes 8 s or more on one vCPU, so leaving it to the
// first video FinalizeUpload on an instance spends most of that request's 20 s deadline and the check fails with
// moderation_unavailable until the client retries. Safe to call more than once and while screening runs: every caller
// shares the one compile.
func WarmVideoDecoder() (time.Duration, error) {
	d := currentVideoDecoder()
	if d == nil {
		return 0, ErrVideoDecoderUnavailable
	}
	return d.Warm()
}

// FreeVideoDecoderEmbed releases any embedded FFmpeg WASM payload when running in remote screening mode.
func FreeVideoDecoderEmbed() {
	if d := currentVideoDecoder(); d != nil {
		d.Free()
	}
}

func runVideoDecoder(ctx context.Context, d VideoDecoder, dir, name string, args ...string) ([]byte, error) {
	out, err := d.Run(ctx, dir, name, args...)
	if err != nil {
		if ctx.Err() != nil {
			return nil, ctx.Err()
		}
		return nil, refuseInvalid("video_decode")
	}
	return out, nil
}

// videoSampleCount returns zero for durations outside the post limits.
func videoSampleCount(seconds float64) int {
	if !(seconds > 0 && seconds <= (5*time.Minute).Seconds()) {
		return 0
	}
	return max(4, int(math.Ceil(seconds/20)))
}

// maxKeyframeSnap is how far back a sample may move to land on a keyframe. The app's encoders write one every 1 s
// (Android) or 2 s (web), so their clips always snap; a clip with sparser keyframes keeps the exact seek.
const maxKeyframeSnap = 3.0

// videoSeekPositions returns the -ss value for each of samples evenly spaced times in a clip of duration seconds.
// An exact seek decodes every frame from the previous keyframe up to the time: in the WebAssembly decoder that is
// about 0.2 s per 1080p frame, so up to ~7 s per sample on a phone clip with a 1 s keyframe interval, and the four
// samples of a short clip overran the 10 s budget. Seeking to the keyframe at or before the time decodes one frame.
// The move is bounded by maxKeyframeSnap so the screened frames stay spread over the clip; beyond it, and before
// the first keyframe, the exact time is kept. Times are the decoder's own (keyframes are its pts_time strings).
func videoSeekPositions(duration float64, samples int, keyframes []string) []string {
	type key struct {
		at   float64
		text string
	}
	var keys []key
	for _, k := range keyframes {
		if at, err := strconv.ParseFloat(k, 64); err == nil && !math.IsNaN(at) && !math.IsInf(at, 0) {
			keys = append(keys, key{at, k})
		}
	}
	slices.SortFunc(keys, func(a, b key) int { return cmp.Compare(a.at, b.at) })
	positions := make([]string, samples)
	for i := range positions {
		at := duration * float64(i) / float64(samples)
		positions[i] = fmt.Sprintf("%.6f", at)
		// The last keyframe at or before the time.
		j, _ := slices.BinarySearchFunc(keys, at, func(k key, t float64) int {
			if k.at <= t {
				return -1
			}
			return 1
		})
		if j > 0 && at-keys[j-1].at <= maxKeyframeSnap {
			positions[i] = keys[j-1].text
		}
	}
	return positions
}

func videoSheet(ctx context.Context, dir string, d *Doc) ([]byte, error) {
	decoder := currentVideoDecoder()
	if decoder == nil {
		return nil, ErrVideoDecoderUnavailable
	}
	if _, err := decoder.Warm(); err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	raw, err := runVideoDecoder(ctx, decoder, dir, "ffprobe", "-v", "error", "-f", "mov", "-show_entries", "stream=codec_name,codec_type,width,height:stream_tags:stream_side_data=rotation:format=duration:format_tags", "-of", "json", "/clip.mp4")
	if err != nil {
		return nil, err
	}
	var probe struct {
		Streams []struct {
			Codec         string `json:"codec_name"`
			Kind          string `json:"codec_type"`
			Width, Height int
			Side          []struct{ Rotation int } `json:"side_data_list"`
			Tags          map[string]string
		}
		Format struct {
			Duration string
			Tags     map[string]string
		}
	}
	if json.Unmarshal(raw, &probe) != nil {
		return nil, refuseInvalid("video_metadata")
	}
	// Privacy: a clip that still carries where it was recorded (a QuickTime or ISO location tag) is refused; the client
	// drops all metadata (-map_metadata -1), so this reaches only other clients.
	if tagsHaveLocation(probe.Format.Tags) {
		return nil, refuseLocation("video_location")
	}
	for _, st := range probe.Streams {
		if tagsHaveLocation(st.Tags) {
			return nil, refuseLocation("video_location")
		}
	}
	duration, err := strconv.ParseFloat(probe.Format.Duration, 64)
	samples := videoSampleCount(duration)
	if err != nil || samples == 0 {
		return nil, refuseInvalid("video_duration")
	}
	videos, audios := 0, 0
	for _, s := range probe.Streams {
		switch s.Kind {
		case "video":
			videos++
			w, h := s.Width, s.Height
			for _, side := range s.Side {
				if side.Rotation%180 != 0 {
					w, h = h, w
					break
				}
			}
			if s.Codec != "h264" || !geometryOK(d, true, w, h) {
				return nil, refuseInvalid("video_format")
			}
		case "audio":
			audios++
			if s.Codec != "aac" {
				return nil, refuseInvalid("audio_format")
			}
		default:
			return nil, refuseInvalid("video_tracks")
		}
	}
	if videos != 1 || audios > 1 {
		return nil, refuseInvalid("video_tracks")
	}
	// Keyframe times, so each sample decodes one frame rather than a whole group of pictures (videoSeekPositions).
	keys, err := runVideoDecoder(ctx, decoder, dir, "ffprobe", "-v", "error", "-f", "mov", "-select_streams", "v:0", "-show_entries", "packet=pts_time,flags", "-of", "csv=p=0", "/clip.mp4")
	if err != nil {
		return nil, err
	}
	var keyframes []string
	for line := range strings.Lines(string(keys)) {
		if pts, flags, ok := strings.Cut(strings.TrimSpace(line), ","); ok && strings.HasPrefix(flags, "K") {
			keyframes = append(keyframes, pts)
		}
	}
	positions := videoSeekPositions(duration, samples, keyframes)
	// Scale the number of sampled frames with clip length, retaining one bounded contact sheet.
	cols := int(math.Ceil(math.Sqrt(float64(samples))))
	rows := (samples + cols - 1) / cols
	sheet := image.NewRGBA(image.Rect(0, 0, cols*320, rows*240))
	for i := 0; i < samples; i++ {
		// flags=area averages each output pixel over its source block, the right filter for an ~8x downscale; in the
		// WebAssembly build it is also about 0.3 s a frame cheaper than the default bicubic.
		frame, err := runVideoDecoder(ctx, decoder, dir, "ffmpeg", "-v", "error", "-ss", positions[i], "-f", "mov", "-i", "/clip.mp4", "-map", "0:v:0", "-frames:v", "1", "-vf", "scale=320:240:force_original_aspect_ratio=decrease:flags=area", "-f", "image2pipe", "-c:v", "mjpeg", "pipe:1")
		if err != nil {
			return nil, err
		}
		img, err := jpeg.Decode(bytes.NewReader(frame))
		if err != nil {
			return nil, refuseInvalid("video_frame")
		}
		start := image.Pt(i%cols*320, i/cols*240)
		draw.Draw(sheet, img.Bounds().Add(start), img, image.Point{}, draw.Src)
	}
	var out bytes.Buffer
	err = jpeg.Encode(&out, sheet, nil)
	return out.Bytes(), err
}

// videoContactSheet builds the video's contact sheet through the SheetMaker.
func (s *service) videoContactSheet(ctx context.Context, d *Doc, gens verifiedGens) ([]byte, error) {
	res, err := s.sheets.MakeSheet(ctx, s.sheetRequest(SheetKindVideo, d, gens))
	return res.Sheet, err
}

// screenVideo checks a video by its contact sheet (videoContactSheet). The caller's video slot is released as soon as the
// sheet is encoded and the clip is gone (release), before the Vision calls.
func (s *service) screenVideo(ctx context.Context, d *Doc, gens verifiedGens, release func()) (screenResult, error) {
	sheet, err := s.videoContactSheet(ctx, d, gens)
	release()
	if err != nil {
		return screenResult{refundable: 2}, err
	}
	return s.screenAll(ctx, d, []func(context.Context) (SafeSearch, error){
		func(c context.Context) (SafeSearch, error) { return s.Moderator.SafeSearchBytes(c, sheet) },
		func(c context.Context) (SafeSearch, error) { return s.Moderator.SafeSearch(c, d.ThumbUploadPath) },
	})
}
