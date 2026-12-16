package authn

import (
	"os"
	"regexp"
	"strings"
	"testing"
)

// Guards on the Terraform that configures sign-in and watches it (auth Phase 4). They read the .tf files as text, like
// objstore's CORS guard, so a change that reopens a closed provider, or renames a log field the alerts count, fails
// here before a plan is ever run.

const infraRoot = "../../../../infra/terraform/"

func readInfra(t *testing.T, rel string) string {
	t.Helper()
	raw, err := os.ReadFile(infraRoot + rel)
	if err != nil {
		t.Fatalf("read %s: %v", rel, err)
	}
	return string(raw)
}

// tfBlock returns the brace-balanced body of the first block in src whose opening line matches header (a regexp
// matched from the start of a line, up to but not including the `{`).
func tfBlock(t *testing.T, src, header string) string {
	t.Helper()
	loc := regexp.MustCompile(`(?m)^\s*` + header + `\s*\{`).FindStringIndex(src)
	if loc == nil {
		t.Fatalf("block %s not found", header)
	}
	depth := 1
	for i := loc[1]; i < len(src); i++ {
		switch src[i] {
		case '{':
			depth++
		case '}':
			if depth--; depth == 0 {
				return src[loc[1]:i]
			}
		}
	}
	t.Fatalf("block %s is not closed", header)
	return ""
}

// tfSets reports whether body sets key = value on a line of its own (a trailing comment allowed).
func tfSets(body, key, value string) bool {
	return regexp.MustCompile(`(?m)^\s*` + regexp.QuoteMeta(key) + `\s*=\s*` + regexp.QuoteMeta(value) + `\s*(//.*|#.*)?$`).MatchString(body)
}

// TestAuthTerraform_SignInProviders pins the providers the API's identity gate is built around: email+password, one
// account per email, and no phone or anonymous sign-in. Anonymous tokens pass IdentityGate only against the emulator;
// turning anonymous sign-in on in a real project would hand out sessions the gate then refuses on every call.
func TestAuthTerraform_SignInProviders(t *testing.T) {
	cfg := tfBlock(t, readInfra(t, "modules/firebase/auth.tf"), `resource "google_identity_platform_config" "default"`)
	signIn := tfBlock(t, cfg, `sign_in`)

	if !tfSets(signIn, "allow_duplicate_emails", "false") {
		t.Error("sign_in.allow_duplicate_emails must be false (one account per email; a second provider links)")
	}
	email := tfBlock(t, signIn, `email`)
	if !tfSets(email, "enabled", "true") || !tfSets(email, "password_required", "true") {
		t.Error("sign_in.email must be enabled with password_required = true (no passwordless email links)")
	}
	if !tfSets(tfBlock(t, signIn, `phone_number`), "enabled", "false") {
		t.Error("sign_in.phone_number must stay disabled: the app offers no phone sign-in and IdentityGate refuses it")
	}
	if !tfSets(tfBlock(t, signIn, `anonymous`), "enabled", "false") {
		t.Error("sign_in.anonymous must stay disabled: anonymous exists only on the local Auth emulator")
	}
}

// TestAuthTerraform_PIIAndAllowlistDefaults: request logging (which writes email addresses) is off unless an env opts
// in, and prod neither opts in nor adds dev-only redirect domains to the OAuth allowlist.
func TestAuthTerraform_PIIAndAllowlistDefaults(t *testing.T) {
	vars := readInfra(t, "modules/firebase/variables.tf")
	if !tfSets(tfBlock(t, vars, `variable "auth_request_logging"`), "default", "false") {
		t.Error(`variable "auth_request_logging" must default to false (its log lines carry email addresses)`)
	}

	prod := readInfra(t, "envs/prod/main.tf")
	if regexp.MustCompile(`(?m)^\s*auth_request_logging\s*=\s*true`).MatchString(prod) {
		t.Error("prod must not turn on Identity Platform request logging (PII); auth_event=session_started is the PII-safe record")
	}
	if m := regexp.MustCompile(`(?m)^\s*auth_extra_authorized_domains\s*=\s*\[([^\]]*)\]`).FindStringSubmatch(prod); m != nil {
		for _, bad := range []string{"localhost", "127.0.0.1", ".local"} {
			if strings.Contains(m[1], bad) {
				t.Errorf("prod auth_extra_authorized_domains lists %q: a dev-only OAuth redirect domain in prod", bad)
			}
		}
	}
}

// TestAuthMetrics_MatchLogFields ties the free log-based metrics in modules/monitoring to the field names this package
// logs. Renaming a field without its filter leaves the counter, and its alert, silently at zero.
func TestAuthMetrics_MatchLogFields(t *testing.T) {
	src := readInfra(t, "modules/monitoring/main.tf")
	for metric, want := range map[string]string{
		"auth_token_rejected":     `jsonPayload.` + fieldAuthFail + `:*`,
		"auth_revocation_refused": `jsonPayload.` + fieldRevocationRefused + `=true`,
		"auth_sessions_started":   `jsonPayload.auth_event=\"` + AuditEventSessionStarted + `\"`,
	} {
		body := tfBlock(t, src, `resource "google_logging_metric" "`+metric+`"`)
		filter := regexp.MustCompile(`(?m)^\s*filter\s*=\s*"(.*)"\s*$`).FindStringSubmatch(body)
		if filter == nil || !strings.Contains(filter[1], want) {
			t.Errorf("google_logging_metric.%s filter = %v, want it to contain %s", metric, filter, want)
		}
	}
	if !strings.Contains(tfBlock(t, src, `resource "google_logging_metric" "auth_sessions_started"`), `"provider" = "EXTRACT(jsonPayload.provider)"`) {
		t.Error("auth_sessions_started must label by the session_started line's provider field")
	}
	// The anomaly alert is billable: it stays behind the same opt-in as the refused-token alert.
	if !tfSets(tfBlock(t, src, `resource "google_monitoring_alert_policy" "auth_session_anomaly"`), "count", "var.enable_auth_failure_alert ? 1 : 0") {
		t.Error("auth_session_anomaly must be created only when var.enable_auth_failure_alert is true (alert policies are billable)")
	}
}
