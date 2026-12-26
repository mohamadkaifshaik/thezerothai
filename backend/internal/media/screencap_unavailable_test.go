package media

import (
	"errors"
	"testing"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// The app tells an image-check outage (the upload is kept, Retry on its tile) from any other busy answer by this
// metadata alone: both are UNAVAILABLE with a retry_after and no reason.
func TestScreeningUnavailableNamesTheImageChecks(t *testing.T) {
	var ae *apierr.Error
	if !errors.As(screeningUnavailable(errors.New("down")), &ae) {
		t.Fatal("not an apierr.Error")
	}
	if ae.Code != connect.CodeUnavailable || ae.RetryAfter != screeningRetryAfter {
		t.Fatalf("code = %v, retry after = %v", ae.Code, ae.RetryAfter)
	}
	if got := ae.Metadata["unavailable"]; got != "image_checks" {
		t.Fatalf(`metadata["unavailable"] = %q, want "image_checks"`, got)
	}
}
