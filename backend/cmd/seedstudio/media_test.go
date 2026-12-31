package main

import (
	"bytes"
	"encoding/binary"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"os"
	"os/exec"
	"path/filepath"
	"testing"

	mediav1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1"
)

// exifJPEG is a 64x32 photo, red on the left half and blue on the right, whose EXIF block says how a camera held it.
func exifJPEG(t *testing.T, orientation uint16, order binary.AppendByteOrder) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, 64, 32))
	for y := range 32 {
		for x := range 64 {
			c := color.RGBA{R: 255, A: 255}
			if x >= 32 {
				c = color.RGBA{B: 255, A: 255}
			}
			img.Set(x, y, c)
		}
	}
	var buf bytes.Buffer
	if err := jpeg.Encode(&buf, img, &jpeg.Options{Quality: 95}); err != nil {
		t.Fatal(err)
	}
	mark := "II"
	if order == binary.AppendByteOrder(binary.BigEndian) {
		mark = "MM"
	}
	tiff := order.AppendUint16([]byte(mark), 42)
	tiff = order.AppendUint32(tiff, 8)      // the first directory
	tiff = order.AppendUint16(tiff, 1)      // one entry
	tiff = order.AppendUint16(tiff, 0x0112) // Orientation
	tiff = order.AppendUint16(tiff, 3)      // SHORT
	tiff = order.AppendUint32(tiff, 1)
	tiff = order.AppendUint16(tiff, orientation)
	tiff = order.AppendUint16(tiff, 0)
	tiff = order.AppendUint32(tiff, 0)
	exif := append([]byte("Exif\x00\x00"), tiff...)
	out := []byte{0xFF, 0xD8, 0xFF, 0xE1}
	out = binary.BigEndian.AppendUint16(out, uint16(len(exif)+2))
	out = append(out, exif...)
	return append(out, buf.Bytes()[2:]...)
}

func writeFile(t *testing.T, name string, raw []byte) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), name)
	if err := os.WriteFile(path, raw, 0o600); err != nil {
		t.Fatal(err)
	}
	return path
}

// A phone stores a photo as the sensor saw it and notes how it was held. The note is lost when the photo is encoded again, so
// the pixels are turned first; otherwise it is published lying on its side.
func TestPreparePhotoTurnsItUpright(t *testing.T) {
	red := func(c color.Color) bool { r, _, b, _ := c.RGBA(); return r > b }
	for _, tc := range []struct {
		orientation uint16
		order       binary.AppendByteOrder
		w, h        int
		redAt       image.Point // a point of the upright photo inside its red half
	}{
		{1, binary.LittleEndian, 64, 32, image.Pt(8, 16)},
		{2, binary.LittleEndian, 64, 32, image.Pt(56, 16)},
		{3, binary.BigEndian, 64, 32, image.Pt(56, 16)},
		{4, binary.LittleEndian, 64, 32, image.Pt(8, 16)},
		{5, binary.LittleEndian, 32, 64, image.Pt(16, 8)},
		{6, binary.BigEndian, 32, 64, image.Pt(16, 8)},
		{7, binary.LittleEndian, 32, 64, image.Pt(16, 56)},
		{8, binary.LittleEndian, 32, 64, image.Pt(16, 56)},
		{9, binary.LittleEndian, 64, 32, image.Pt(8, 16)}, // no such value: left as it is
	} {
		path := writeFile(t, "a.jpg", exifJPEG(t, tc.orientation, tc.order))
		prep, err := prepareMediaFile(path, mediav1.MediaPurpose_MEDIA_PURPOSE_POST)
		if err != nil {
			t.Fatalf("orientation %d: %v", tc.orientation, err)
		}
		img, err := jpeg.Decode(bytes.NewReader(prep.FullBytes))
		if err != nil {
			t.Fatal(err)
		}
		if int(prep.Width) != tc.w || int(prep.Height) != tc.h || img.Bounds().Dx() != tc.w || img.Bounds().Dy() != tc.h {
			t.Fatalf("orientation %d: %dx%d, want %dx%d", tc.orientation, prep.Width, prep.Height, tc.w, tc.h)
		}
		other := image.Pt(tc.w-1-tc.redAt.X, tc.h-1-tc.redAt.Y)
		if !red(img.At(tc.redAt.X, tc.redAt.Y)) || red(img.At(other.X, other.Y)) {
			t.Fatalf("orientation %d: the photo is not upright", tc.orientation)
		}
	}
}

// JPEG has no transparency: a logo's clear background must come out white, not black.
func TestPrepareTransparentPNGGetsAWhiteBackground(t *testing.T) {
	var buf bytes.Buffer
	if err := png.Encode(&buf, image.NewNRGBA(image.Rect(0, 0, 32, 32))); err != nil {
		t.Fatal(err)
	}
	path := writeFile(t, "logo.png", buf.Bytes())
	for _, purpose := range []mediav1.MediaPurpose{mediav1.MediaPurpose_MEDIA_PURPOSE_POST, mediav1.MediaPurpose_MEDIA_PURPOSE_AVATAR} {
		prep, err := prepareMediaFile(path, purpose)
		if err != nil {
			t.Fatal(err)
		}
		img, err := jpeg.Decode(bytes.NewReader(prep.FullBytes))
		if err != nil {
			t.Fatal(err)
		}
		if r, _, _, _ := img.At(4, 4).RGBA(); r < 0xF000 {
			t.Fatalf("%s: the clear background came out dark (%#x)", purpose, r)
		}
	}
}

// The API reads a clip's size as it is shown. A phone's upright clip is stored lying down with a note to turn it, so its stored
// size was refused as wrong.
func TestPrepareVideoGivesTheSizeItIsShownAt(t *testing.T) {
	for _, tool := range []string{"ffmpeg", "ffprobe"} {
		if _, err := exec.LookPath(tool); err != nil {
			t.Skip(tool + " is not installed")
		}
	}
	dir := t.TempDir()
	flat, upright := filepath.Join(dir, "flat.mp4"), filepath.Join(dir, "upright.mp4")
	for _, args := range [][]string{
		{"-y", "-f", "lavfi", "-i", "color=c=red:s=320x180:d=1", "-pix_fmt", "yuv420p", flat},
		{"-y", "-display_rotation", "90", "-i", flat, "-c", "copy", upright},
	} {
		if out, err := exec.Command("ffmpeg", args...).CombinedOutput(); err != nil {
			t.Skipf("this ffmpeg cannot make the test clip: %v %s", err, out)
		}
	}
	for path, want := range map[string]image.Point{flat: {X: 320, Y: 180}, upright: {X: 180, Y: 320}} {
		prep, err := prepareMediaFile(path, mediav1.MediaPurpose_MEDIA_PURPOSE_POST)
		if err != nil {
			t.Fatal(err)
		}
		if int(prep.Width) != want.X || int(prep.Height) != want.Y {
			t.Errorf("%s: %dx%d, want %v", filepath.Base(path), prep.Width, prep.Height, want)
		}
	}
}
