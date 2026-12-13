package media

import (
	"context"
	"encoding/binary"
	"errors"
	"os"
	"path/filepath"
	"testing"
)

// tiffIFD0 is a minimal TIFF structure (byte order order) whose IFD0 holds the given tags, each a SHORT of value 1.
func tiffIFD0(order binary.ByteOrder, tags ...uint16) []byte {
	b := make([]byte, 8+2+12*len(tags)+4)
	if order == binary.LittleEndian {
		copy(b, "II*\x00")
	} else {
		copy(b, "MM\x00*")
	}
	order.PutUint32(b[4:8], 8)
	order.PutUint16(b[8:10], uint16(len(tags)))
	for i, tag := range tags {
		e := b[10+12*i:]
		order.PutUint16(e[0:2], tag)
		order.PutUint16(e[2:4], 3) // SHORT
		order.PutUint32(e[4:8], 1)
		order.PutUint16(e[8:10], 1)
	}
	return b
}

// withSegment inserts one marker segment right after SOI.
func withSegment(jpg []byte, marker byte, payload []byte) []byte {
	out := append([]byte{}, jpg[:2]...)
	out = append(out, jpegSegment(marker, payload)...)
	return append(out, jpg[2:]...)
}

func exifPayload(tiff []byte) []byte { return append([]byte("Exif\x00\x00"), tiff...) }

const exifOrientationTag = 0x0112

func TestJPEGLocationMetadata(t *testing.T) {
	plain := stdJPEG(t, 20, 10)
	tests := []struct {
		name string
		in   []byte
		want bool
	}{
		{"client photo", clientFixture(t, "client-post-160x120.jpg"), false},
		{"encoder output, no metadata", plain, false},
		{"fixture with no scan, read whole", jpegSized("T", 20, 10), false},
		{"EXIF with orientation only", withSegment(plain, 0xE1, exifPayload(tiffIFD0(binary.LittleEndian, exifOrientationTag))), false},
		{"EXIF with a GPS IFD (little endian)", withSegment(plain, 0xE1, exifPayload(tiffIFD0(binary.LittleEndian, exifOrientationTag, exifGPSInfoTag))), true},
		{"EXIF with a GPS IFD (big endian)", withSegment(plain, 0xE1, exifPayload(tiffIFD0(binary.BigEndian, exifGPSInfoTag))), true},
		{"EXIF that cannot be parsed", withSegment(plain, 0xE1, exifPayload([]byte("II*\x00\xff\xff\x00\x00"))), true},
		{"EXIF whose IFD0 runs past the block", withSegment(plain, 0xE1, exifPayload(tiffIFD0(binary.LittleEndian, exifGPSInfoTag)[:12])), true},
		{"XMP naming a GPS position", withSegment(plain, 0xE1, append([]byte("http://ns.adobe.com/xap/1.0/\x00"), `<x:xmpmeta><rdf:Description exif:GPSLatitude="37,46.49N"/></x:xmpmeta>`...)), true},
		{"XMP with no location", withSegment(plain, 0xE1, append([]byte("http://ns.adobe.com/xap/1.0/\x00"), `<x:xmpmeta><rdf:Description xmp:Rating="5"/></x:xmpmeta>`...)), false},
		{"extended XMP", withSegment(plain, 0xE1, append([]byte("http://ns.adobe.com/xmp/extension/\x00"), make([]byte, 40)...)), true},
		{"other APP1", withSegment(plain, 0xE1, []byte("vendor data")), false},
		{"GPS EXIF after a large APP2", withSegment(withSegment(plain, 0xE1, exifPayload(tiffIFD0(binary.LittleEndian, exifGPSInfoTag))), 0xE2, make([]byte, 30000)), true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			head := tt.in
			if len(head) > jpegHeadBytes {
				head = head[:jpegHeadBytes]
			}
			if got := hasLocationMetadata(ContentTypeJPEG, head, int64(len(tt.in))); got != tt.want {
				t.Fatalf("hasLocationMetadata = %v, want %v", got, tt.want)
			}
		})
	}

	t.Run("segment past the bytes read", func(t *testing.T) {
		big := withAPP(plain, 65000)
		if !hasLocationMetadata(ContentTypeJPEG, big[:jpegHeadBytes], int64(len(big))) {
			t.Fatal("a segment the read cuts off was accepted")
		}
	})
	t.Run("file goes on past a read that ends between segments", func(t *testing.T) {
		head := jpegSized("T", 20, 10)
		if !hasLocationMetadata(ContentTypeJPEG, head, int64(len(head))+100) {
			t.Fatal("a read that never reached the scan was accepted")
		}
	})
}

func TestWebPLocationMetadata(t *testing.T) {
	still := chunk("VP8 ", append(vp8Frame(20, 10), "px"...))
	tests := []struct {
		name string
		in   []byte
		want bool
	}{
		{"simple lossy", webpSized("F", 20, 10), false},
		{"simple lossless", riff(chunk("VP8L", vp8lHeader(20, 10))), false},
		{"extended with ICC only", riff(vp8xCanvas(0x20, 20, 10), chunk("ICCP", make([]byte, 30)), still), false},
		{"EXIF flag set", riff(vp8xCanvas(0x08, 20, 10), still), true},
		{"XMP flag set", riff(vp8xCanvas(0x04, 20, 10), still), true},
		{"EXIF chunk after the image, flag clear", riff(vp8xCanvas(0, 20, 10), still, chunk("EXIF", exifPayload(tiffIFD0(binary.LittleEndian, exifGPSInfoTag)))), true},
		{"XMP chunk before the image", riff(vp8xCanvas(0, 20, 10), chunk("XMP ", []byte("<x/>")), still), true},
		{"bytes after a simple file's image", append(webpSized("F", 20, 10), "trailing"...), true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := hasLocationMetadata(ContentTypeWebP, tt.in, int64(len(tt.in))); got != tt.want {
				t.Fatalf("hasLocationMetadata = %v, want %v", got, tt.want)
			}
		})
	}
}

func TestVideoTagsLocation(t *testing.T) {
	for _, tc := range []struct {
		tags map[string]string
		want bool
	}{
		{nil, false},
		{map[string]string{"major_brand": "isom", "encoder": "Lavf60.16.100"}, false},
		{map[string]string{"location": "+37.7749-122.4194/"}, true},
		{map[string]string{"location-eng": "+37.7749-122.4194/"}, true},
		{map[string]string{"com.apple.quicktime.location.ISO6709": "+37.7749-122.4194+010.000/"}, true},
		{map[string]string{"©xyz": "+37.7749-122.4194/"}, true},
	} {
		if got := tagsHaveLocation(tc.tags); got != tc.want {
			t.Errorf("tagsHaveLocation(%v) = %v, want %v", tc.tags, got, tc.want)
		}
	}
}

// location-clip.mp4 is blue-clip.mp4 with a location tag on the container and the video stream.
func TestVideoSheetRefusesLocation(t *testing.T) {
	clip, err := os.ReadFile("testdata/location-clip.mp4")
	if err != nil {
		t.Fatal(err)
	}
	dir := t.TempDir()
	if err = os.WriteFile(filepath.Join(dir, "clip.mp4"), clip, 0600); err != nil {
		t.Fatal(err)
	}
	_, err = videoSheet(context.Background(), dir, &Doc{Width: 64, Height: 48})
	var ref *gifRefusal
	if !errors.As(err, &ref) || ref.reason != reasonLocation {
		t.Fatalf("err = %v, want a location refusal", err)
	}
}

// The location refusal keeps its own reason across the media-screen round trip, and nothing goes to Vision.
func TestRemoteSheets_VideoWithLocationIsRejected(t *testing.T) {
	clip, err := os.ReadFile("testdata/location-clip.mp4")
	if err != nil {
		t.Fatal(err)
	}
	e := remoteEnv(t, envOpts{})
	poster := jpegSized("poster", 32, 24)
	it := item(clip, poster, ContentTypeMP4)
	it.Width, it.Height, it.ThumbContentType = 64, 48, ContentTypeJPEG
	ctx := context.Background()
	targets, err := e.svc.CreateUpload(ctx, uidA, CreateUploadInput{IdempotencyKey: key1, Purpose: PurposePost, Items: []UploadItem{it}})
	if err != nil {
		t.Fatal(err)
	}
	id := targets[0].MediaID
	e.obj.upload[uploadObject(uidA, id, "mp4")] = fakeObject{data: clip, contentType: ContentTypeMP4}
	e.obj.upload[uploadThumbObject(uidA, id, "jpg")] = fakeObject{data: poster, contentType: ContentTypeJPEG}
	results, err := e.svc.FinalizeUpload(ctx, uidA, []FinalizeItem{{MediaID: id}})
	if err != nil {
		t.Fatal(err)
	}
	if results[0].Status != StatusRejected || results[0].RejectionReason != reasonLocation || len(e.mod.byteCalls) != 0 || len(e.obj.public) != 0 {
		t.Fatalf("results = %+v, sheets %d, public %d", results, len(e.mod.byteCalls), len(e.obj.public))
	}
}

// A photo or thumbnail with location metadata is rejected with its own reason before any Vision unit is spent, and
// nothing reaches the public bucket.
func TestFinalizeRefusesLocationMetadata(t *testing.T) {
	gps := func(t *testing.T, w, h int) []byte {
		return withSegment(stdJPEG(t, w, h), 0xE1, exifPayload(tiffIFD0(binary.LittleEndian, exifOrientationTag, exifGPSInfoTag)))
	}
	tests := []struct {
		name        string
		ct          string
		full, thumb func(t *testing.T) []byte
		wantReady   bool
	}{
		{"photo with orientation-only EXIF", ContentTypeJPEG,
			func(t *testing.T) []byte {
				return withSegment(stdJPEG(t, 20, 10), 0xE1, exifPayload(tiffIFD0(binary.LittleEndian, exifOrientationTag)))
			},
			func(t *testing.T) []byte { return stdJPEG(t, 10, 5) }, true},
		{"photo with GPS", ContentTypeJPEG, func(t *testing.T) []byte { return gps(t, 20, 10) }, func(t *testing.T) []byte { return stdJPEG(t, 10, 5) }, false},
		{"thumbnail with GPS", ContentTypeJPEG, func(t *testing.T) []byte { return stdJPEG(t, 20, 10) }, func(t *testing.T) []byte { return gps(t, 10, 5) }, false},
		{"WebP with an EXIF chunk", ContentTypeWebP,
			func(*testing.T) []byte {
				return riff(vp8xCanvas(0x08, 20, 10), chunk("VP8 ", vp8Frame(20, 10)), chunk("EXIF", exifPayload(tiffIFD0(binary.LittleEndian, exifGPSInfoTag))))
			},
			func(*testing.T) []byte { return webpSized("T", 10, 5) }, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			e := newEnv(t, envOpts{screenThumb: true})
			tg := e.createDims(t, PurposePost, "l", tt.ct, 20, 10, tt.full(t), tt.thumb(t))
			r, err := e.finalizeErr(t, tg.MediaID)
			if err != nil {
				t.Fatal(err)
			}
			if tt.wantReady {
				if r.Status != StatusReady {
					t.Fatalf("result = %+v, want READY", r)
				}
				return
			}
			if r.Status != StatusRejected || r.RejectionReason != reasonLocation {
				t.Fatalf("result = %+v, want REJECTED for location", r)
			}
			if got := e.units(); got != 0 || len(e.mod.calls) != 0 || len(e.obj.public) != 0 {
				t.Fatalf("vision units = %d calls = %v public = %d, want none", got, e.mod.calls, len(e.obj.public))
			}
		})
	}
}
