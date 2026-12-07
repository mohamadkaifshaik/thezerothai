package media

import (
	"bytes"
	"context"
	"image/jpeg"
	"os"
	"path/filepath"
	"testing"
	"time"
)

// blue-clip.mp4 is one second of synthetic blue H.264 video, 64x48 at 8 fps.
func TestVideoScreeningFrames(t *testing.T) {
	clip, err := os.ReadFile("testdata/blue-clip.mp4")
	if err != nil {
		t.Fatal(err)
	}
	dir := t.TempDir()
	path := filepath.Join(dir, "clip.mp4")
	if err = os.WriteFile(path, clip, 0600); err != nil {
		t.Fatal(err)
	}
	sheet, err := videoSheet(context.Background(), dir, &Doc{Width: 64, Height: 48})
	if err != nil {
		t.Fatal(err)
	}
	img, err := jpeg.Decode(bytes.NewReader(sheet))
	if err != nil {
		t.Fatal(err)
	}
	for _, x := range []int{160, 480} {
		for _, y := range []int{120, 360} {
			r, g, b, _ := img.At(x, y).RGBA()
			if b < 50000 || r > 10000 || g > 10000 {
				t.Fatalf("no blue sample at %d,%d", x, y)
			}
		}
	}
	if _, err = videoSheet(context.Background(), dir, &Doc{Width: 48, Height: 64}); err == nil {
		t.Fatal("accepted incorrect declared dimensions")
	}
	if err = os.WriteFile(path, clip[:24], 0600); err != nil {
		t.Fatal(err)
	}
	if _, err = videoSheet(context.Background(), dir, &Doc{Width: 64, Height: 48}); err == nil {
		t.Fatal("accepted truncated MP4")
	}
}

func TestPostVideoPublication(t *testing.T) {
	clip, err := os.ReadFile("testdata/blue-clip.mp4")
	if err != nil {
		t.Fatal(err)
	}
	for _, blocked := range []bool{false, true} {
		e := newEnv(t, envOpts{})
		poster := jpegSized("poster", 32, 24)
		it := item(clip, poster, ContentTypeMP4)
		it.Width, it.Height, it.ThumbContentType = 64, 48, ContentTypeJPEG
		it.VideoLabels = 2 | 8 | 16
		ctx := context.Background()
		targets, err := e.svc.CreateUpload(ctx, uidA, CreateUploadInput{IdempotencyKey: key1, Purpose: PurposePost, Items: []UploadItem{it}})
		if err != nil {
			t.Fatal(err)
		}
		id := targets[0].MediaID
		fullPath, thumbPath := uploadObject(uidA, id, "mp4"), uploadThumbObject(uidA, id, "jpg")
		e.obj.upload[fullPath] = fakeObject{data: clip, contentType: ContentTypeMP4}
		e.obj.upload[thumbPath] = fakeObject{data: poster, contentType: ContentTypeJPEG}
		if blocked {
			e.mod.by[thumbPath] = SafeSearch{Adult: LikelihoodVeryLikely}
		}
		results, err := e.svc.FinalizeUpload(ctx, uidA, []FinalizeItem{{MediaID: id}})
		if err != nil {
			t.Fatal(err)
		}
		if len(e.mod.byteCalls) != 1 {
			t.Fatal("missing frame screening")
		}
		if blocked {
			if results[0].Status != StatusRejected || len(e.obj.public) != 0 {
				t.Fatalf("blocked clip published: %+v", results)
			}
		} else if results[0].Status != StatusReady || results[0].Ref.ContentType != ContentTypeMP4 ||
			results[0].Ref.VideoLabels != it.VideoLabels || len(e.obj.public) != 2 {
			t.Fatalf("clip publication: %+v", results)
		}
	}
}

// The generated clip is five minutes of synthetic H.264 video at one frame per second.
func TestFiveMinuteVideo(t *testing.T) {
	dir := t.TempDir()
	clip, err := os.ReadFile("testdata/five-minute-clip.mp4")
	if err != nil {
		t.Fatal(err)
	}
	if err = os.WriteFile(filepath.Join(dir, "clip.mp4"), clip, 0600); err != nil {
		t.Fatal(err)
	}
	sheet, err := videoSheet(context.Background(), dir, &Doc{Width: 64, Height: 48})
	if err != nil {
		t.Fatal(err)
	}
	img, err := jpeg.Decode(bytes.NewReader(sheet))
	if err != nil {
		t.Fatal(err)
	}
	for i := range 15 {
		r, g, b, _ := img.At(i%4*320+160, i/4*240+120).RGBA()
		if b < 50000 || r > 10000 || g > 10000 {
			t.Fatalf("missing sample %d", i)
		}
	}
}

func TestPostVideoDurationLimits(t *testing.T) {
	for _, tc := range []struct {
		seconds float64
		want    int
	}{{0, 0}, {0.1, 4}, {120, 6}, {300, 15}, {300.001, 0}} {
		if got := videoSampleCount(tc.seconds); got != tc.want {
			t.Errorf("%g seconds: got %d samples, want %d", tc.seconds, got, tc.want)
		}
	}
}

// A sample seeks to the keyframe at or before its time when one is close: decoding a whole group of pictures in
// the WebAssembly decoder costs seconds per sample on a 1080p clip, one keyframe well under one.
func TestVideoSeekPositions(t *testing.T) {
	// A phone clip: keyframes every second from 0.1087, as the app's encoders write them (1 s Android, 2 s web).
	phone := []string{"0.108700", "1.108044", "2.109344", "3.106767", "4.106289", "5.105478", "6.106378", "7.104200"}
	for _, tc := range []struct {
		name      string
		duration  float64
		samples   int
		keyframes []string
		want      []string
	}{
		{"snaps back to the nearest keyframe", 8, 4, phone, []string{"0.000000", "1.108044", "3.106767", "5.105478"}},
		{"a time before the first keyframe keeps its exact seek", 8, 4, []string{"0.500000", "2.000000", "4.000000", "6.000000"},
			[]string{"0.000000", "2.000000", "4.000000", "6.000000"}},
		// A keyframe more than 3 s back would screen a frame far from the sample: seek exactly, as before.
		{"sparse keyframes keep the exact seek", 20, 4, []string{"0.000000", "9.000000"},
			[]string{"0.000000", "5.000000", "9.000000", "15.000000"}},
		{"no keyframes listed keeps the exact seek", 8, 4, nil, []string{"0.000000", "2.000000", "4.000000", "6.000000"}},
		{"unsorted or unreadable entries are ignored", 8, 2, []string{"4.000000", "N/A", "0.000000"},
			[]string{"0.000000", "4.000000"}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			got := videoSeekPositions(tc.duration, tc.samples, tc.keyframes)
			if len(got) != len(tc.want) {
				t.Fatalf("got %v, want %v", got, tc.want)
			}
			for i := range got {
				if got[i] != tc.want[i] {
					t.Fatalf("got %v, want %v", got, tc.want)
				}
			}
		})
	}
}

// Startup warms the decoder (cmd/api) so the first video FinalizeUpload on an instance does not compile it inside its
// deadline; screening then reuses that compile instead of starting another.
func TestWarmVideoDecoderIsShared(t *testing.T) {
	if _, err := WarmVideoDecoder(); err != nil {
		t.Fatalf("warm: %v", err)
	}
	took, err := WarmVideoDecoder()
	if err != nil {
		t.Fatalf("second warm: %v", err)
	}
	if took > time.Second {
		t.Fatalf("second warm took %v; want the first compile reused", took)
	}
	first, _ := loadVideoDecoder()
	second, _ := loadVideoDecoder()
	if first == nil || first != second {
		t.Fatal("screening must reuse the warmed decoder")
	}
}

func TestLibraryRefPreservesVideoLabels(t *testing.T) {
	lib := NewLibrary(nil, "https://cdn.example")
	ref := lib.ref(&Doc{
		ID:          "1000000000000000001",
		PublicPath:  "p.mp4",
		ThumbPath:   "t.jpg",
		ContentType: ContentTypeMP4,
		VideoLabels: 2 | 8,
	})
	if ref.VideoLabels != 2|8 {
		t.Fatalf("VideoLabels = %d, want %d", ref.VideoLabels, 2|8)
	}
}

func TestLimitedBufferEnforcesCap(t *testing.T) {
	b := &limitedBuffer{limit: 8}
	if _, err := b.Write([]byte("12345678")); err != nil {
		t.Fatalf("exact limit write failed: %v", err)
	}
	if b.exceeded {
		t.Fatal("exceeded should be false at exact limit")
	}
	if _, err := b.Write([]byte("9")); err == nil || !b.exceeded {
		t.Fatalf("over-limit write: err=%v exceeded=%v, want error and exceeded=true", err, b.exceeded)
	}
}
