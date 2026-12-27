package config

import (
	"fmt"
	"os"
	"regexp"
	"slices"
	"strings"
)

// BillingSandboxConfig is local-only until production billing rollout is ready.
type BillingSandboxConfig struct {
	Enabled      bool
	SecretAPIKey string
}

func (c BillingSandboxConfig) String() string {
	return fmt.Sprintf("billing sandbox enabled=%t (key redacted)", c.Enabled)
}

// validRevenueCatSecretKey reports whether key has the shape of a RevenueCat secret API key. The length floor is well under a
// real key's: it catches a truncated or placeholder value.
func validRevenueCatSecretKey(key string) bool {
	return strings.HasPrefix(key, "sk_") && len(key) >= 20 && !strings.ContainsAny(key, "\r\n")
}

func loadBillingSandbox(env string) (BillingSandboxConfig, error) {
	v := os.Getenv("BILLING_SANDBOX_ENABLED")
	if v == "" || v == "false" {
		return BillingSandboxConfig{}, nil
	}
	if v != "true" || env != "local" {
		return BillingSandboxConfig{}, fmt.Errorf("config: billing sandbox requires ENV=local and BILLING_SANDBOX_ENABLED=true")
	}
	key := os.Getenv("REVENUECAT_SECRET_API_KEY")
	if !validRevenueCatSecretKey(key) {
		return BillingSandboxConfig{}, fmt.Errorf("config: billing sandbox requires a RevenueCat secret API key")
	}
	return BillingSandboxConfig{Enabled: true, SecretAPIKey: key}, nil
}

// maxBillingDevPlusUIDs bounds BILLING_DEV_PLUS_UIDS: it is a short list of test accounts, not a grant mechanism.
const maxBillingDevPlusUIDs = 50

var firebaseUID = regexp.MustCompile(`^[A-Za-z0-9_-]{1,128}$`)

// loadBillingDevPlus reads BILLING_DEV_PLUS_UIDS: comma-separated Firebase uids (not public ids) that the API treats
// as verified Plus without RevenueCat, so subscription-gated features can be developed and tested before the store is
// set up. Refused outside ENV=dev and ENV=local, so it can never grant anything in production.
func loadBillingDevPlus(env string) ([]string, error) {
	raw := splitCSV(os.Getenv("BILLING_DEV_PLUS_UIDS"))
	if len(raw) == 0 {
		return nil, nil
	}
	if env != "dev" && env != "local" {
		return nil, fmt.Errorf("config: BILLING_DEV_PLUS_UIDS is only allowed with ENV=dev or ENV=local")
	}
	if len(raw) > maxBillingDevPlusUIDs {
		return nil, fmt.Errorf("config: BILLING_DEV_PLUS_UIDS lists %d uids, at most %d", len(raw), maxBillingDevPlusUIDs)
	}
	var out []string
	for _, uid := range raw {
		if !firebaseUID.MatchString(uid) {
			return nil, fmt.Errorf("config: BILLING_DEV_PLUS_UIDS entry %q is not a Firebase uid", uid)
		}
		if !slices.Contains(out, uid) {
			out = append(out, uid)
		}
	}
	return out, nil
}
