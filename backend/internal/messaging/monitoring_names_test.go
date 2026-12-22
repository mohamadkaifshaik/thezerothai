package messaging

import (
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"testing"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// monitoringFilter is the filter of a log-based metric of infra/terraform/modules/monitoring, unescaped.
func monitoringFilter(t *testing.T, metric string) string {
	t.Helper()
	tf, err := os.ReadFile(filepath.Join("..", "..", "..", "infra", "terraform", "modules", "monitoring", "main.tf"))
	if err != nil {
		t.Skipf("monitoring module not in this checkout: %v", err)
	}
	m := regexp.MustCompile(`(?s)resource "google_logging_metric" "` + metric + `" \{.*?filter\s*=\s*"([^\n]*)"\n`).FindSubmatch(tf)
	if m == nil {
		t.Fatalf("metric %s or its filter not found", metric)
	}
	return regexp.MustCompile(`\\(.)`).ReplaceAllString(string(m[1]), "$1")
}

// The message metrics (P0.6) match log lines and fields by name: a renamed one would silently stop counting.
func TestMonitoringMetricNamesAreLogged(t *testing.T) {
	lines := regexp.MustCompile(`messaging_group_[a-z_]+`).FindAllString(monitoringFilter(t, "messaging_group_repair"), -1)
	want := []string{logGroupCommitRefused, logGroupBadCommit, logGroupRejoin, logGroupReset}
	slices.Sort(lines)
	slices.Sort(want)
	if !slices.Equal(lines, want) {
		t.Errorf("the repair metric counts %v, this package logs %v", lines, want)
	}
	if f := monitoringFilter(t, "messaging_stale_epoch"); !regexp.MustCompile(`jsonPayload\.error_reason="STALE_EPOCH"`).MatchString(f) ||
		commonv1.ErrorReason_ERROR_REASON_STALE_EPOCH.String() != "ERROR_REASON_STALE_EPOCH" || staleEpoch(1, 2, "").Reason != commonv1.ErrorReason_ERROR_REASON_STALE_EPOCH {
		t.Errorf("the stale epoch metric does not match the answer's reason: %s", f)
	}
}

// The read-limit metric names the methods that share the read bucket (apiserver/ratelimit_config.go), no more and no less.
func TestMonitoringReadLimitCountsTheReadBucket(t *testing.T) {
	f := monitoringFilter(t, "messaging_read_rate_limited")
	if want := `jsonPayload.` + ratelimit.FieldRateLimit + `="user"`; !regexp.MustCompile(regexp.QuoteMeta(want)).MatchString(f) {
		t.Errorf("filter %s lacks %s", f, want)
	}
	m := regexp.MustCompile(`MessagingService/\(([A-Za-z|]+)\)`).FindStringSubmatch(f)
	if m == nil {
		t.Fatalf("no methods in %s", f)
	}
	src, err := os.ReadFile(filepath.Join("..", "apiserver", "ratelimit_config.go"))
	if err != nil {
		t.Fatal(err)
	}
	var want []string
	for _, p := range regexp.MustCompile(`MessagingService(\w+)Procedure:\s+rlMessagesRead,`).FindAllSubmatch(src, -1) {
		want = append(want, string(p[1]))
	}
	slices.Sort(want)
	got := regexp.MustCompile(`[A-Za-z]+`).FindAllString(m[1], -1)
	slices.Sort(got)
	if len(want) < 5 || !slices.Equal(got, want) {
		t.Errorf("the metric counts %v, the read bucket holds %v", got, want)
	}
}
