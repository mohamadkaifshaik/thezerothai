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

// On Cloud Run the service fails closed as the API does: no emulator host, and a project for its log lines.
func TestLoadMediaScreenConfig_CloudRun(t *testing.T) {
	for _, tc := range []struct {
		name    string
		set     map[string]string
		wantErr bool
	}{
		{"deployed", map[string]string{"K_SERVICE": "media-screen", "GOOGLE_CLOUD_PROJECT": "p"}, false},
		{"deployed with an emulator host", map[string]string{"K_SERVICE": "media-screen", "GOOGLE_CLOUD_PROJECT": "p", "STORAGE_EMULATOR_HOST": "localhost:9199"}, true},
		{"deployed without a project", map[string]string{"K_SERVICE": "media-screen"}, true},
		{"local with an emulator host", map[string]string{"STORAGE_EMULATOR_HOST": "localhost:9199"}, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			tc.set["MEDIA_UPLOAD_BUCKET"] = "b"
			_, err := loadMediaScreenConfig(func(k string) string { return tc.set[k] })
			if (err != nil) != tc.wantErr {
				t.Fatalf("err = %v, want an error: %v", err, tc.wantErr)
			}
		})
	}
}
