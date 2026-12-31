package main

import (
	"bytes"
	"context"
	"crypto/md5" //nolint:gosec // G501: GCS signed uploads require a Content-MD5 header
	"encoding/base64"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"hash/crc32"
	"image"
	"image/color"
	"image/draw"
	"image/gif"
	"image/jpeg"
	_ "image/png"
	"io"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"

	"connectrpc.com/connect"

	mediav1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1"
)

const (
	maxImageBytes = 2 * 1024 * 1024
	maxThumbBytes = 256 * 1024
	maxVideoBytes = 96 * 1024 * 1024
	videoPartSize = 8 * 1024 * 1024
	// Valid base83 placeholder BlurHash accepted by MediaService.FinalizeUpload.
	defaultBlurHash = "L6PZfSi_.AyE_3t7t7R**0o#DgR4"
)

type preparedMedia struct {
	ContentType      string
	ThumbContentType string
	FullBytes        []byte
	ThumbBytes       []byte
	Width            int32
	Height           int32
	IsVideo          bool
}

// UploadLocalMedia prepares a local image (JPEG/PNG/WebP/GIF) or MP4 video and runs
// Dzeroth's full MediaService.CreateUpload -> signed PUT -> FinalizeUpload flow.
func UploadLocalMedia(
	ctx context.Context,
	pc *PersonaClient,
	purpose mediav1.MediaPurpose,
	localPath string,
	idemKey string,
) (string, error) {
	prep, err := prepareMediaFile(localPath, purpose)
	if err != nil {
		return "", err
	}
	return uploadPreparedMedia(ctx, pc, purpose, prep, idemKey)
}

// UploadMediaBytes prepares uploaded bytes (from the Admin Dashboard Quick Composer) and runs
// Dzeroth's MediaService upload flow.
func UploadMediaBytes(
	ctx context.Context,
	pc *PersonaClient,
	purpose mediav1.MediaPurpose,
	filename string,
	raw []byte,
	idemKey string,
) (string, error) {
	tmpDir, err := os.MkdirTemp("", "seedstudio-upload-*")
	if err != nil {
		return "", err
	}
	defer os.RemoveAll(tmpDir)
	tmpFile := filepath.Join(tmpDir, filepath.Base(filename))
	if err := os.WriteFile(tmpFile, raw, 0o600); err != nil {
		return "", err
	}
	return UploadLocalMedia(ctx, pc, purpose, tmpFile, idemKey)
}

func prepareMediaFile(path string, purpose mediav1.MediaPurpose) (*preparedMedia, error) {
	raw, err := os.ReadFile(path) //nolint:gosec // G304/G703: media file the founder chose in the workbook or dashboard
	if err != nil {
		return nil, fmt.Errorf("read media file %q: %w", path, err)
	}
	ext := strings.ToLower(filepath.Ext(path))

	switch ext {
	case ".mp4":
		if purpose != mediav1.MediaPurpose_MEDIA_PURPOSE_POST {
			return nil, fmt.Errorf("MP4 video is only allowed for POST media")
		}
		if len(raw) > maxVideoBytes {
			return nil, fmt.Errorf("video %q exceeds 96 MiB limit (%d bytes)", path, len(raw))
		}
		w, h, thumb, err := probeAndThumbVideo(path)
		if err != nil {
			return nil, err
		}
		return &preparedMedia{
			ContentType:      "video/mp4",
			ThumbContentType: "image/jpeg",
			FullBytes:        raw,
			ThumbBytes:       thumb,
			Width:            clampInt32(w),
			Height:           clampInt32(h),
			IsVideo:          true,
		}, nil

	case ".gif":
		if purpose != mediav1.MediaPurpose_MEDIA_PURPOSE_POST {
			return nil, fmt.Errorf("GIF is only allowed for POST media")
		}
		if len(raw) > maxImageBytes {
			return nil, fmt.Errorf("GIF %q exceeds 2 MiB limit", path)
		}
		g, err := gif.DecodeAll(bytes.NewReader(raw))
		if err != nil {
			return nil, fmt.Errorf("decode GIF %q: %w", path, err)
		}
		if len(g.Image) == 0 {
			return nil, fmt.Errorf("GIF %q has no frames", path)
		}
		w := g.Config.Width
		h := g.Config.Height
		if w > 1280 || h > 1280 {
			return nil, fmt.Errorf("GIF %q dimensions %dx%d exceed 1280px", path, w, h)
		}
		thumb, err := encodeJPEGThumb(g.Image[0], 480)
		if err != nil {
			return nil, err
		}
		return &preparedMedia{
			ContentType:      "image/gif",
			ThumbContentType: "image/jpeg",
			FullBytes:        raw,
			ThumbBytes:       thumb,
			Width:            clampInt32(w),
			Height:           clampInt32(h),
		}, nil

	case ".jpg", ".jpeg", ".png":
		img, _, err := image.Decode(bytes.NewReader(raw))
		if err != nil {
			return nil, fmt.Errorf("decode image %q: %w", path, err)
		}
		img = upright(img, jpegOrientation(raw))
		if purpose == mediav1.MediaPurpose_MEDIA_PURPOSE_AVATAR || purpose == mediav1.MediaPurpose_MEDIA_PURPOSE_COMMUNITY_AVATAR {
			fullImg := resizeSquare(img, 400)
			thumbImg := resizeSquare(img, 96)
			fullBytes, err := encodeJPEGWithin(fullImg, maxImageBytes)
			if err != nil {
				return nil, err
			}
			thumbBytes, err := encodeJPEGWithin(thumbImg, maxThumbBytes)
			if err != nil {
				return nil, err
			}
			return &preparedMedia{
				ContentType:      "image/jpeg",
				ThumbContentType: "image/jpeg",
				FullBytes:        fullBytes,
				ThumbBytes:       thumbBytes,
				Width:            400,
				Height:           400,
			}, nil
		}
		// Post image: ensure JPEG <= 2 MiB and generate thumbnail <= 256 KiB.
		fullImg := img
		b := fullImg.Bounds()
		if b.Dx() > 2048 || b.Dy() > 2048 {
			fullImg = resizeMaxSide(fullImg, 2048)
		}
		fullBytes, err := encodeJPEGWithin(fullImg, maxImageBytes)
		if err != nil {
			return nil, err
		}
		thumbBytes, err := encodeJPEGThumb(fullImg, 480)
		if err != nil {
			return nil, err
		}
		fb := fullImg.Bounds()
		return &preparedMedia{
			ContentType:      "image/jpeg",
			ThumbContentType: "image/jpeg",
			FullBytes:        fullBytes,
			ThumbBytes:       thumbBytes,
			Width:            clampInt32(fb.Dx()),
			Height:           clampInt32(fb.Dy()),
		}, nil

	default:
		return nil, fmt.Errorf("unsupported media extension %q (use .jpg, .jpeg, .png, .gif, or .mp4)", ext)
	}
}

func probeAndThumbVideo(videoPath string) (int, int, []byte, error) {
	if _, err := exec.LookPath("ffmpeg"); err != nil {
		return 0, 0, nil, fmt.Errorf("ffmpeg is required on PATH to upload MP4 videos (for poster thumbnail & dimensions)")
	}
	w, h := 1280, 720
	if _, err := exec.LookPath("ffprobe"); err == nil {
		out, err := exec.Command("ffprobe", "-v", "error", "-select_streams", "v:0", //nolint:gosec // G702: argv only (no shell) on a local file the founder chose
			"-show_entries", "stream=width,height", "-of", "json", videoPath).Output()
		if err == nil {
			var probe struct {
				Streams []struct {
					Width  int `json:"width"`
					Height int `json:"height"`
				} `json:"streams"`
			}
			if json.Unmarshal(out, &probe) == nil && len(probe.Streams) > 0 {
				if probe.Streams[0].Width > 0 && probe.Streams[0].Height > 0 {
					w = probe.Streams[0].Width
					h = probe.Streams[0].Height
				}
			}
		}
	}
	tmpThumb := filepath.Join(os.TempDir(), fmt.Sprintf("seedstudio-thumb-%d.jpg", time.Now().UnixNano()))
	defer os.Remove(tmpThumb)
	cmd := exec.Command("ffmpeg", "-y", "-ss", "00:00:00.5", "-i", videoPath, "-frames:v", "1", "-vf", "scale=480:-2", "-q:v", "4", tmpThumb) //nolint:gosec // G702: argv only (no shell) on a local file the founder chose
	if out, err := cmd.CombinedOutput(); err != nil {
		// Retry at 0.0s for very short clips.
		cmd2 := exec.Command("ffmpeg", "-y", "-i", videoPath, "-frames:v", "1", "-vf", "scale=480:-2", "-q:v", "4", tmpThumb) //nolint:gosec // G702: argv only (no shell) on a local file the founder chose
		if out2, err2 := cmd2.CombinedOutput(); err2 != nil {
			return 0, 0, nil, fmt.Errorf("ffmpeg thumbnail failed: %v (%s / %s)", err2, string(out), string(out2))
		}
	}
	thumbBytes, err := os.ReadFile(tmpThumb)
	if err != nil {
		return 0, 0, nil, fmt.Errorf("read video thumbnail: %w", err)
	}
	// ffprobe gives the stored size; a phone's upright clip is stored lying down with a note to turn it, which ffmpeg has done
	// to the thumbnail. The API wants the size it is shown at.
	if cfg, err := jpeg.DecodeConfig(bytes.NewReader(thumbBytes)); err == nil && (w > h && cfg.Width < cfg.Height || w < h && cfg.Width > cfg.Height) {
		w, h = h, w
	}
	return w, h, thumbBytes, nil
}

func uploadPreparedMedia(
	ctx context.Context,
	pc *PersonaClient,
	purpose mediav1.MediaPurpose,
	prep *preparedMedia,
	idemKey string,
) (string, error) {
	item := &mediav1.UploadItem{
		ContentType:      prep.ContentType,
		FullSizeBytes:    int64(len(prep.FullBytes)),
		ThumbSizeBytes:   int64(len(prep.ThumbBytes)),
		Width:            prep.Width,
		Height:           prep.Height,
		ThumbMd5:         base64MD5(prep.ThumbBytes),
		ThumbContentType: prep.ThumbContentType,
	}
	useParts := prep.IsVideo && len(prep.FullBytes) > videoPartSize
	if useParts {
		for off := 0; off < len(prep.FullBytes); off += videoPartSize {
			end := off + videoPartSize
			if end > len(prep.FullBytes) {
				end = len(prep.FullBytes)
			}
			item.FullPartMd5S = append(item.FullPartMd5S, base64MD5(prep.FullBytes[off:end]))
		}
		item.FullCrc32C = base64CRC32C(prep.FullBytes)
	} else {
		item.FullMd5 = base64MD5(prep.FullBytes)
	}

	createResp, err := pc.Media.CreateUpload(ctx, connect.NewRequest(&mediav1.CreateUploadRequest{
		IdempotencyKey: idemKey,
		Purpose:        purpose,
		Items:          []*mediav1.UploadItem{item},
	}))
	if err != nil {
		return "", fmt.Errorf("CreateUpload: %w", err)
	}
	if len(createResp.Msg.Targets) == 0 {
		return "", fmt.Errorf("CreateUpload returned no targets")
	}
	target := createResp.Msg.Targets[0]

	httpClient := &http.Client{Timeout: 120 * time.Second}
	if useParts {
		for i, partTarget := range target.FullParts {
			off := i * videoPartSize
			end := off + videoPartSize
			if end > len(prep.FullBytes) {
				end = len(prep.FullBytes)
			}
			if err := putSignedURL(ctx, httpClient, partTarget, prep.FullBytes[off:end], true); err != nil {
				return "", fmt.Errorf("upload video part %d: %w", i, err)
			}
		}
	} else {
		if err := putSignedURL(ctx, httpClient, target.Full, prep.FullBytes, false); err != nil {
			return "", fmt.Errorf("upload full object: %w", err)
		}
	}
	if err := putSignedURL(ctx, httpClient, target.Thumb, prep.ThumbBytes, false); err != nil {
		return "", fmt.Errorf("upload thumb object: %w", err)
	}

	// FinalizeUpload with bounded retry for transient SafeSearch / video screening busy states.
	finKey := idemKey + "_fin"
	if len(finKey) > 64 {
		finKey = finKey[:64]
	}
	var lastErr error
	for attempt := 0; attempt < 5; attempt++ {
		finResp, err := pc.Media.FinalizeUpload(ctx, connect.NewRequest(&mediav1.FinalizeUploadRequest{
			IdempotencyKey: finKey,
			Items: []*mediav1.FinalizeItem{{
				MediaId:  target.MediaId,
				Blurhash: defaultBlurHash,
			}},
		}))
		if err != nil {
			lastErr = err
			if connect.CodeOf(err) == connect.CodeUnavailable || connect.CodeOf(err) == connect.CodeFailedPrecondition {
				time.Sleep(time.Duration(attempt+1) * 2 * time.Second)
				continue
			}
			return "", fmt.Errorf("FinalizeUpload: %w", err)
		}
		if len(finResp.Msg.Results) == 0 {
			return "", fmt.Errorf("FinalizeUpload returned no results")
		}
		res := finResp.Msg.Results[0]
		if res.Status == mediav1.MediaStatus_MEDIA_STATUS_READY || res.Status == mediav1.MediaStatus_MEDIA_STATUS_READY_UNSCREENED {
			return res.MediaId, nil
		}
		return "", fmt.Errorf("media %s rejected (%s): %s", res.MediaId, res.Status, res.RejectionReason)
	}
	return "", fmt.Errorf("FinalizeUpload failed after retries: %w", lastErr)
}

func putSignedURL(ctx context.Context, client *http.Client, target *mediav1.SignedUpload, data []byte, allow412 bool) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodPut, target.Url, bytes.NewReader(data)) //nolint:gosec // G704: signed upload URL issued by our own MediaService
	if err != nil {
		return err
	}
	for k, v := range target.Headers {
		req.Header.Set(k, v)
	}
	resp, err := client.Do(req) //nolint:gosec // G704: signed upload URL issued by our own MediaService
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode >= 200 && resp.StatusCode < 300 {
		return nil
	}
	if allow412 && resp.StatusCode == http.StatusPreconditionFailed {
		return nil
	}
	body, _ := io.ReadAll(resp.Body)
	return fmt.Errorf("PUT HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(body)))
}

func base64MD5(b []byte) string {
	sum := md5.Sum(b) // #nosec G401 -- required by GCS Content-MD5 signed upload contract
	return base64.StdEncoding.EncodeToString(sum[:])
}

func base64CRC32C(b []byte) string {
	table := crc32.MakeTable(crc32.Castagnoli)
	sum := crc32.Checksum(b, table)
	var buf [4]byte
	binary.BigEndian.PutUint32(buf[:], sum)
	return base64.StdEncoding.EncodeToString(buf[:])
}

func resizeMaxSide(src image.Image, maxSide int) image.Image {
	b := src.Bounds()
	w, h := b.Dx(), b.Dy()
	if w <= maxSide && h <= maxSide {
		return src
	}
	var nw, nh int
	if w >= h {
		nw = maxSide
		nh = max(1, h*maxSide/w)
	} else {
		nh = maxSide
		nw = max(1, w*maxSide/h)
	}
	return scaleImage(src, nw, nh)
}

func resizeSquare(src image.Image, size int) image.Image {
	b := src.Bounds()
	w, h := b.Dx(), b.Dy()
	side := min(w, h)
	x0 := b.Min.X + (w-side)/2
	y0 := b.Min.Y + (h-side)/2
	dst := image.NewRGBA(image.Rect(0, 0, size, size))
	for y := 0; y < size; y++ {
		sy := y0 + y*side/size
		for x := 0; x < size; x++ {
			sx := x0 + x*side/size
			dst.Set(x, y, color.RGBAModel.Convert(src.At(sx, sy)))
		}
	}
	return dst
}

func scaleImage(src image.Image, nw, nh int) image.Image {
	b := src.Bounds()
	w, h := b.Dx(), b.Dy()
	dst := image.NewRGBA(image.Rect(0, 0, nw, nh))
	for y := 0; y < nh; y++ {
		sy := b.Min.Y + y*h/nh
		for x := 0; x < nw; x++ {
			sx := b.Min.X + x*w/nw
			dst.Set(x, y, color.RGBAModel.Convert(src.At(sx, sy)))
		}
	}
	return dst
}

// jpegOrientation is the EXIF Orientation of a JPEG (1 to 8: how the camera was held), or 1 when there is none.
func jpegOrientation(raw []byte) int {
	if len(raw) < 4 || raw[0] != 0xFF || raw[1] != 0xD8 {
		return 1
	}
	for p := 2; p+4 <= len(raw) && raw[p] == 0xFF && raw[p+1] != 0xDA; {
		size := int(binary.BigEndian.Uint16(raw[p+2:]))
		if size < 2 || p+2+size > len(raw) {
			return 1
		}
		if tiff, ok := bytes.CutPrefix(raw[p+4:p+2+size], []byte("Exif\x00\x00")); ok && raw[p+1] == 0xE1 {
			return tiffOrientation(tiff)
		}
		p += 2 + size
	}
	return 1
}

func tiffOrientation(tiff []byte) int {
	if len(tiff) < 8 {
		return 1
	}
	var order binary.ByteOrder = binary.BigEndian
	if tiff[0] == 'I' {
		order = binary.LittleEndian
	}
	dir := int64(order.Uint32(tiff[4:]))
	if dir+2 > int64(len(tiff)) {
		return 1
	}
	entries := tiff[dir+2:]
	for range order.Uint16(tiff[dir:]) {
		if len(entries) < 12 {
			return 1
		}
		if order.Uint16(entries) == 0x0112 {
			if o := int(order.Uint16(entries[8:])); o >= 1 && o <= 8 {
				return o
			}
			return 1
		}
		entries = entries[12:]
	}
	return 1
}

// upright turns or mirrors src so that a photo with this EXIF orientation shows the way it was taken. Encoding a photo again
// drops the EXIF block, so the pixels have to be right.
func upright(src image.Image, orientation int) image.Image {
	if orientation < 2 || orientation > 8 {
		return src
	}
	b := src.Bounds()
	w, h := b.Dx(), b.Dy()
	dw, dh := w, h
	if orientation >= 5 {
		dw, dh = h, w
	}
	dst := image.NewRGBA(image.Rect(0, 0, dw, dh))
	for y := range dh {
		for x := range dw {
			var sx, sy int
			switch orientation {
			case 2:
				sx, sy = w-1-x, y
			case 3:
				sx, sy = w-1-x, h-1-y
			case 4:
				sx, sy = x, h-1-y
			case 5:
				sx, sy = y, x
			case 6:
				sx, sy = y, h-1-x
			case 7:
				sx, sy = w-1-y, h-1-x
			case 8:
				sx, sy = w-1-y, x
			}
			dst.Set(x, y, src.At(b.Min.X+sx, b.Min.Y+sy))
		}
	}
	return dst
}

// onWhite is src on a white background: JPEG has no transparency, and a clear pixel is encoded as black.
func onWhite(src image.Image) image.Image {
	if o, ok := src.(interface{ Opaque() bool }); ok && o.Opaque() {
		return src
	}
	b := src.Bounds()
	dst := image.NewRGBA(b)
	draw.Draw(dst, b, image.White, image.Point{}, draw.Src)
	draw.Draw(dst, b, src, b.Min, draw.Over)
	return dst
}

func encodeJPEGThumb(src image.Image, maxSide int) ([]byte, error) {
	return encodeJPEGWithin(resizeMaxSide(src, maxSide), maxThumbBytes)
}

func encodeJPEGWithin(img image.Image, limit int) ([]byte, error) {
	img = onWhite(img)
	for _, q := range []int{85, 75, 65, 50, 35} {
		var buf bytes.Buffer
		if err := jpeg.Encode(&buf, img, &jpeg.Options{Quality: q}); err != nil {
			return nil, err
		}
		if buf.Len() <= limit {
			return buf.Bytes(), nil
		}
	}
	return nil, fmt.Errorf("could not compress image below %d bytes", limit)
}
