package media

import (
	"bytes"
	"encoding/binary"
	"strings"
)

// Location metadata (privacy). The official client re-encodes every photo without EXIF and strips video metadata, but
// FinalizeUpload must not rely on that: an older build, a script or a modified client can upload a camera original
// whose EXIF, XMP or MP4 tags carry where the photo or clip was taken, and Publish copies the bytes unchanged. These
// checks read only the pinned head verify already has (no extra object read) and fail closed: metadata the check
// cannot see the end of is refused, not guessed.
//
// A GIF needs no check here: scanGIF already refuses every application block but the loop block (XMP lives in one).

// exifGPSInfoTag is the IFD0 tag that points at the GPS IFD (EXIF 2.3, tag 0x8825).
const exifGPSInfoTag = 0x8825

var (
	exifHeader      = []byte("Exif\x00\x00")
	xmpHeader       = []byte("http://ns.adobe.com/xap/1.0/\x00")
	xmpExtHeader    = []byte("http://ns.adobe.com/xmp/extension/\x00")
	xmpLocationKeys = [][]byte{[]byte("GPSLatitude"), []byte("GPSLongitude"), []byte("GPSAltitude"), []byte("GPSDestLatitude"), []byte("GPSDestLongitude")}
)

// hasLocationMetadata reports whether head, the pinned first bytes of an image of the given content type whose full
// object is size bytes, carries location metadata or metadata the check cannot read to its end. Only JPEG and WebP are
// checked; other types report false.
func hasLocationMetadata(contentType string, head []byte, size int64) bool {
	switch contentType {
	case ContentTypeJPEG:
		return jpegHasLocation(head, size)
	case ContentTypeWebP:
		return webpHasMetadata(head, size)
	}
	return false
}

// jpegHasLocation walks the marker segments from SOI to the first SOS (where entropy-coded data starts and no more
// metadata segments are read by viewers before the image). It refuses:
//   - an APP1 EXIF block whose IFD0 has a GPS IFD pointer, or whose TIFF structure it cannot parse;
//   - an APP1 XMP packet that names a GPS property, and any extended-XMP segment (a packet split across segments
//     cannot be checked one segment at a time);
//   - a walk that leaves the bytes read before reaching SOS while the file goes on (metadata may lie beyond).
//
// A file read whole that simply ends (the test fixtures carry no scan) is clean.
func jpegHasLocation(head []byte, size int64) bool {
	whole := int64(len(head)) >= size
	if len(head) < 2 || head[0] != 0xFF || head[1] != 0xD8 {
		return false // not a JPEG; the magic-byte sniff refuses it
	}
	pos := 2
	for {
		// Fill bytes (0xFF) may precede a marker.
		for pos < len(head) && head[pos] == 0xFF && pos+1 < len(head) && head[pos+1] == 0xFF {
			pos++
		}
		if pos+2 > len(head) {
			return !whole
		}
		if head[pos] != 0xFF {
			return true // not a marker where one must be: refuse rather than guess
		}
		marker := head[pos+1]
		switch {
		case marker == 0xDA || marker == 0xD9: // SOS or EOI: no more header segments
			return false
		case marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7): // TEM, RSTn: no length
			pos += 2
			continue
		}
		if pos+4 > len(head) {
			return !whole
		}
		n := int(binary.BigEndian.Uint16(head[pos+2 : pos+4]))
		if n < 2 {
			return true
		}
		end := pos + 2 + n
		if end > len(head) {
			return true // a segment that runs past the read: its content cannot be checked
		}
		if marker == 0xE1 && app1HasLocation(head[pos+4:end]) {
			return true
		}
		pos = end
	}
}

// app1HasLocation checks one APP1 payload (after the length field).
func app1HasLocation(p []byte) bool {
	switch {
	case bytes.HasPrefix(p, exifHeader):
		return exifHasGPS(p[len(exifHeader):])
	case bytes.HasPrefix(p, xmpExtHeader):
		return true
	case bytes.HasPrefix(p, xmpHeader):
		return xmpHasLocation(p[len(xmpHeader):])
	}
	return false
}

// exifHasGPS reports whether the TIFF structure t has a GPS IFD pointer in IFD0. A structure it cannot parse counts
// as having one (fail closed).
func exifHasGPS(t []byte) bool {
	if len(t) < 8 {
		return true
	}
	var order binary.ByteOrder
	switch string(t[:4]) {
	case "II*\x00":
		order = binary.LittleEndian
	case "MM\x00*":
		order = binary.BigEndian
	default:
		return true
	}
	off := int64(order.Uint32(t[4:8]))
	if off < 8 || off+2 > int64(len(t)) {
		return true
	}
	count := int64(order.Uint16(t[off : off+2]))
	if off+2+count*12 > int64(len(t)) {
		return true
	}
	for i := range count {
		e := off + 2 + i*12
		if order.Uint16(t[e:e+2]) == exifGPSInfoTag {
			return true
		}
	}
	return false
}

// xmpHasLocation reports whether an XMP packet names a GPS property. The check is by name, so it holds whatever
// namespace prefix the packet binds (exif:GPSLatitude, xmpGImg..., a custom prefix).
func xmpHasLocation(p []byte) bool {
	for _, k := range xmpLocationKeys {
		if bytes.Contains(p, k) {
			return true
		}
	}
	return false
}

// webpHasMetadata reports whether a WebP carries EXIF or XMP, or anything after its image chunk. In an extended WebP
// the EXIF and XMP chunks follow the image data, usually beyond the bytes read, so the check does not look for them
// there; it refuses instead:
//   - a VP8X whose EXIF (0x08) or XMP (0x04) flag is set;
//   - an EXIF or XMP chunk before the image chunk;
//   - any bytes after the image chunk (where the chunks would sit even when the flags lie). A still WebP made without
//     metadata ends with its image chunk.
func webpHasMetadata(head []byte, size int64) bool {
	img, ok := webpStillImage(head)
	if !ok {
		return false // not a still WebP; the still check refuses it
	}
	if img.vp8x != nil && img.vp8x[0]&(0x08|0x04) != 0 {
		return true
	}
	pos := int64(12)
	for pos+8 <= int64(len(head)) {
		id := string(head[pos : pos+4])
		n := int64(binary.LittleEndian.Uint32(head[pos+4 : pos+8]))
		switch strings.TrimSpace(id) {
		case "EXIF", "XMP":
			return true
		case "VP8", "VP8L":
			return pos+8+n+n&1 != size
		}
		pos += 8 + n + n&1
	}
	return true
}

// tagsHaveLocation reports whether any MP4 container or stream tag names a location. FFprobe reports QuickTime and
// ISO user data under keys such as location, location-eng and com.apple.quicktime.location.ISO6709; any key that
// mentions a location or GPS is refused.
func tagsHaveLocation(tags map[string]string) bool {
	for k := range tags {
		k = strings.ToLower(k)
		if strings.Contains(k, "location") || strings.Contains(k, "gps") || strings.Contains(k, "xyz") {
			return true
		}
	}
	return false
}
