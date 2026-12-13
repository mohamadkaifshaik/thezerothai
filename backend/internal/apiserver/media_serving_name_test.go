package apiserver

import "testing"

// servingName accepts only the object names media publishes (media audit M-18): media's extension() writes jpg, webp,
// gif and mp4, never png or jpeg, so a reference ending in either is not ours and is left unsigned.
func TestServingNameMatchesOnlyPublishedExtensions(t *testing.T) {
	const id = "m/1234567890123456789"
	for name, want := range map[string]bool{
		id + ".jpg":   true,
		id + ".webp":  true,
		id + ".gif":   true,
		id + ".mp4":   true,
		id + "_t.jpg": true,
		id + "-0123456789abcdef0123456789abcdef_t.webp": true,
		id + ".png":   false,
		id + ".jpeg":  false,
		id + "_t.png": false,
		id + ".JPG":   false,
		"m/123.jpg":   false,
	} {
		if got := servingName.MatchString(name); got != want {
			t.Errorf("servingName(%q) = %v, want %v", name, got, want)
		}
	}
}
