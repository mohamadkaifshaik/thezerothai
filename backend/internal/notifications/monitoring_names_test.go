package notifications

import (
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
)

// The notification_pipeline log metric (infra/terraform/modules/monitoring, audit P1-12) matches log lines by name. A
// renamed line would silently stop counting, so every name in its filter must still be logged by this package or by
// apiserver's notification wiring.
func TestMonitoringMetricNamesAreLogged(t *testing.T) {
	tf, err := os.ReadFile(filepath.Join("..", "..", "..", "infra", "terraform", "modules", "monitoring", "main.tf"))
	if err != nil {
		t.Skipf("monitoring module not in this checkout: %v", err)
	}
	m := regexp.MustCompile(`(?s)resource "google_logging_metric" "notification_pipeline" \{.*?filter\s*=\s*"([^\n]*)"\n`).FindSubmatch(tf)
	if m == nil {
		t.Fatal("notification_pipeline metric or its filter not found")
	}
	names := regexp.MustCompile(`notification_[a-z_]+`).FindAllString(string(m[1]), -1)
	if len(names) < 5 {
		t.Fatalf("filter names = %v", names)
	}
	var src strings.Builder
	for _, glob := range []string{"*.go", filepath.Join("..", "apiserver", "notification*.go")} {
		files, _ := filepath.Glob(glob)
		for _, f := range files {
			if strings.HasSuffix(f, "_test.go") {
				continue
			}
			b, err := os.ReadFile(f)
			if err != nil {
				t.Fatal(err)
			}
			src.Write(b)
		}
	}
	for _, n := range names {
		if !strings.Contains(src.String(), `"`+n+`"`) {
			t.Errorf("the metric counts %q but no source logs it", n)
		}
	}
}
