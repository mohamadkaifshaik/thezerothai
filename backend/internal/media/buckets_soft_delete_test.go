package media

import (
	"os"
	"regexp"
	"testing"
)

// Every bucket in the media-buckets module must turn Cloud Storage soft delete off. With the default (7 days) a deleted
// post's images, an erased account's media, a rejected upload and a retired avatar stay recoverable, and billed, for a
// week after the app deleted them, which breaks what post_delete (jobs.go), the account eraser (purge.go) and retire.go
// promise. A new bucket must make the same choice explicitly, or this test fails.
func TestMediaBucketsDisableSoftDelete(t *testing.T) {
	raw, err := os.ReadFile("../../../infra/terraform/modules/media-buckets/main.tf")
	if err != nil {
		t.Fatalf("read media-buckets module: %v", err)
	}
	src := string(raw)
	starts := regexp.MustCompile(`(?m)^resource "google_storage_bucket" "([a-z_]+)" \{`).FindAllStringSubmatchIndex(src, -1)
	if len(starts) < 4 {
		t.Fatalf("want at least the upload, media, exports and chat_media buckets, found %d", len(starts))
	}
	off := regexp.MustCompile(`(?s)soft_delete_policy\s*\{\s*retention_duration_seconds\s*=\s*0\s*\}`)
	for i, m := range starts {
		name := src[m[2]:m[3]]
		end := len(src)
		if i+1 < len(starts) {
			end = starts[i+1][0]
		}
		if !off.MatchString(src[m[0]:end]) {
			t.Errorf("bucket %q has no soft_delete_policy { retention_duration_seconds = 0 }: deleted media would stay recoverable for 7 days", name)
		}
	}
}
