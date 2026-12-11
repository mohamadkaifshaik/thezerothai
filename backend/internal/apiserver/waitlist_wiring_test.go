package apiserver

import (
	"slices"
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
)

func TestWaitlistOrigins(t *testing.T) {
	got := waitlistOrigins(config.Config{PublicWebOrigin: "https://dzeroth.com/", ProjectID: "dzeroth-prod"})
	want := []string{"https://dzeroth.com", "https://www.dzeroth.com", "https://dzeroth-prod.web.app", "https://dzeroth-prod.firebaseapp.com"}
	if !slices.Equal(got, want) {
		t.Fatalf("waitlistOrigins = %v, want %v", got, want)
	}
	got = waitlistOrigins(config.Config{PublicWebOrigin: "https://dzeroth-dev.web.app", ProjectID: "dzeroth-dev"})
	if slices.Contains(got, "https://www.dzeroth-dev.web.app") {
		t.Fatalf("www twin added for a subdomain origin: %v", got)
	}
}
