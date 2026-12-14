package main

import "testing"

func TestLoadMediaScreenConfig(t *testing.T) {
	env := map[string]string{"MEDIA_UPLOAD_BUCKET": "p-media-upload", "GOOGLE_CLOUD_PROJECT": "p"}
	c, err := loadMediaScreenConfig(func(k string) string { return env[k] })
	if err != nil || c.port != "8080" || c.uploadBucket != "p-media-upload" || c.projectID != "p" {
		t.Fatalf("config = %+v, %v", c, err)
	}
	if _, err := loadMediaScreenConfig(func(string) string { return "" }); err == nil {
		t.Fatal("a missing MEDIA_UPLOAD_BUCKET must fail startup")
	}
}
