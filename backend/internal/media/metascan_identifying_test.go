package media

import (
	"encoding/binary"
	"testing"
)

// tiffWith builds a TIFF structure whose IFD0 holds ifd0 tags (SHORT 1), plus, when exif is non-nil, an Exif IFD pointer
// to a sub-IFD holding those tags, plus, when ifd1 is set, a one-entry IFD1 (the embedded-thumbnail IFD).
func tiffWith(order binary.ByteOrder, ifd0 []uint16, exif []uint16, ifd1 bool) []byte {
	entries0 := append([]uint16{}, ifd0...)
	if exif != nil {
		entries0 = append(entries0, exifIFDPointerTag)
	}
	size := func(n int) int { return 2 + 12*n + 4 }
	off0 := 8
	offExif := off0 + size(len(entries0))
	off1 := offExif
	if exif != nil {
		off1 += size(len(exif))
	}
	total := off1
	if ifd1 {
		total += size(1)
	}
	b := make([]byte, total)
	if order == binary.LittleEndian {
		copy(b, "II*\x00")
	} else {
		copy(b, "MM\x00*")
	}
	order.PutUint32(b[4:8], uint32(off0))
	writeIFD := func(at int, tags []uint16, next int) {
		order.PutUint16(b[at:at+2], uint16(len(tags)))
		for i, tag := range tags {
			e := b[at+2+12*i:]
			order.PutUint16(e[0:2], tag)
			if tag == exifIFDPointerTag {
				order.PutUint16(e[2:4], 4) // LONG
				order.PutUint32(e[4:8], 1)
				order.PutUint32(e[8:12], uint32(offExif))
				continue
			}
			order.PutUint16(e[2:4], 3) // SHORT
			order.PutUint32(e[4:8], 1)
			order.PutUint16(e[8:10], 1)
		}
		order.PutUint32(b[at+2+12*len(tags):], uint32(next))
	}
	next0 := 0
	if ifd1 {
		next0 = off1
	}
	writeIFD(off0, entries0, next0)
	if exif != nil {
		writeIFD(offExif, exif, 0)
	}
	if ifd1 {
		writeIFD(off1, []uint16{0x0103}, 0) // Compression
	}
	return b
}

const (
	exifMakeTag             = 0x010F
	exifModelTag            = 0x0110
	exifDateTimeOriginalTag = 0x9003
)

func TestJPEGIdentifyingEXIF(t *testing.T) {
	plain := stdJPEG(t, 20, 10)
	with := func(tiff []byte) []byte { return withSegment(plain, 0xE1, exifPayload(tiff)) }
	le, be := binary.LittleEndian, binary.BigEndian
	tests := []struct {
		name string
		in   []byte
		want bool
	}{
		{"client photo", clientFixture(t, "client-post-160x120.jpg"), false},
		{"no EXIF", plain, false},
		{"orientation only", with(tiffWith(le, []uint16{exifOrientationTag}, nil, false)), false},
		{"make, model and capture date", with(tiffWith(le, []uint16{exifMakeTag, exifModelTag}, []uint16{exifDateTimeOriginalTag}, false)), false},
		{"other APP1 data", withSegment(plain, 0xE1, []byte("vendor data")), false},
		{"embedded IFD1 thumbnail", with(tiffWith(le, []uint16{exifOrientationTag}, nil, true)), true},
		{"embedded IFD1 thumbnail (big endian)", with(tiffWith(be, nil, []uint16{exifDateTimeOriginalTag}, true)), true},
		{"artist", with(tiffWith(le, []uint16{exifArtistTag}, nil, false)), true},
		{"camera owner name", with(tiffWith(le, nil, []uint16{exifOwnerNameTag}, false)), true},
		{"body serial number", with(tiffWith(be, []uint16{exifMakeTag}, []uint16{exifDateTimeOriginalTag, exifBodySerialTag}, false)), true},
		{"lens serial number", with(tiffWith(le, nil, []uint16{exifLensSerialTag}, false)), true},
		{"image unique id", with(tiffWith(le, nil, []uint16{exifImageUniqueTag}, false)), true},
		{"maker note", with(tiffWith(le, nil, []uint16{exifMakerNoteTag}, false)), true},
		{"unreadable TIFF", with([]byte("II*\x00\xff\xff\x00\x00")), true},
		{"IFD0 without room for its next-IFD offset", with(tiffIFD0(le, exifOrientationTag)[:8+2+12]), true},
		{"Exif IFD pointer past the block", with(func() []byte {
			b := tiffWith(le, nil, []uint16{exifDateTimeOriginalTag}, false)
			return b[:8+2+12+4] // keeps IFD0 (whose pointer now leads outside), drops the sub-IFD
		}()), true},
		{"identifying EXIF after a large APP2", withSegment(with(tiffWith(le, nil, []uint16{exifBodySerialTag}, false)), 0xE2, make([]byte, 30000)), true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			head := tt.in
			if len(head) > jpegHeadBytes {
				head = head[:jpegHeadBytes]
			}
			if got := jpegHasIdentifyingEXIF(head, int64(len(tt.in))); got != tt.want {
				t.Fatalf("jpegHasIdentifyingEXIF = %v, want %v", got, tt.want)
			}
		})
	}
}

func TestFinalizeRefusesIdentifyingEXIF(t *testing.T) {
	serial := func(t *testing.T, w, h int) []byte {
		return withSegment(stdJPEG(t, w, h), 0xE1, exifPayload(tiffWith(binary.LittleEndian, []uint16{exifMakeTag}, []uint16{exifBodySerialTag}, false)))
	}
	thumbnail := func(t *testing.T, w, h int) []byte {
		return withSegment(stdJPEG(t, w, h), 0xE1, exifPayload(tiffWith(binary.LittleEndian, []uint16{exifOrientationTag}, nil, true)))
	}
	tests := []struct {
		name        string
		full, thumb func(t *testing.T) []byte
		wantReady   bool
	}{
		{"camera make and model only", func(t *testing.T) []byte {
			return withSegment(stdJPEG(t, 20, 10), 0xE1, exifPayload(tiffWith(binary.LittleEndian, []uint16{exifMakeTag, exifModelTag}, nil, false)))
		}, func(t *testing.T) []byte { return stdJPEG(t, 10, 5) }, true},
		{"photo with a body serial", func(t *testing.T) []byte { return serial(t, 20, 10) }, func(t *testing.T) []byte { return stdJPEG(t, 10, 5) }, false},
		{"photo with an embedded thumbnail", func(t *testing.T) []byte { return thumbnail(t, 20, 10) }, func(t *testing.T) []byte { return stdJPEG(t, 10, 5) }, false},
		{"thumbnail with a body serial", func(t *testing.T) []byte { return stdJPEG(t, 20, 10) }, func(t *testing.T) []byte { return serial(t, 10, 5) }, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			e := newEnv(t, envOpts{screenThumb: true})
			tg := e.createDims(t, PurposePost, "i", ContentTypeJPEG, 20, 10, tt.full(t), tt.thumb(t))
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
			if r.Status != StatusRejected || r.RejectionReason != reasonIdentifying {
				t.Fatalf("result = %+v, want REJECTED for identifying EXIF", r)
			}
			if got := e.units(); got != 0 || len(e.mod.calls) != 0 || len(e.obj.public) != 0 {
				t.Fatalf("vision units = %d calls = %v public = %d, want none", got, e.mod.calls, len(e.obj.public))
			}
		})
	}
}
