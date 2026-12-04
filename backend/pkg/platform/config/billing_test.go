package config

import (
	"fmt"
	"strings"
	"testing"
)

func TestBillingSandboxIsLocalOnlyAndRedacted(t *testing.T) {
	t.Setenv("BILLING_SANDBOX_ENABLED", "true")
	t.Setenv("REVENUECAT_SECRET_API_KEY", "sk_test_fixture_not_a_real_key")
	for _, env := range []string{"dev", "prod"} {
		if _, err := loadBillingSandbox(env); err == nil {
			t.Fatal("sandbox accepted nonlocal environment")
		}
	}
	c, err := loadBillingSandbox("local")
	if err != nil || !c.Enabled {
		t.Fatal("local sandbox configuration rejected")
	}
	if strings.Contains(fmt.Sprint(c), "sk_test") {
		t.Fatal("configuration leaked secret")
	}
	t.Setenv("REVENUECAT_SECRET_API_KEY", "test_public_sdk_key")
	if _, err := loadBillingSandbox("local"); err == nil {
		t.Fatal("public SDK key accepted for backend")
	}
}

func TestBillingDevPlusIsDevOrLocalOnly(t *testing.T) {
	t.Setenv("BILLING_DEV_PLUS_UIDS", " alice , bob,,alice")
	for _, env := range []string{"dev", "local"} {
		got, err := loadBillingDevPlus(env)
		if err != nil || fmt.Sprint(got) != "[alice bob]" {
			t.Fatalf("%s: got %v, %v; want [alice bob]", env, got, err)
		}
	}
	if _, err := loadBillingDevPlus("prod"); err == nil {
		t.Fatal("dev Plus allowlist accepted in prod")
	}
	t.Setenv("BILLING_DEV_PLUS_UIDS", "")
	if got, err := loadBillingDevPlus("prod"); err != nil || got != nil {
		t.Fatalf("unset in prod: got %v, %v; want nil, nil", got, err)
	}
	for _, bad := range []string{"has space", "semi;colon", strings.Repeat("a", 129), strings.Repeat("a,", 51)} {
		t.Setenv("BILLING_DEV_PLUS_UIDS", bad)
		if _, err := loadBillingDevPlus("dev"); err == nil {
			t.Fatalf("accepted %q", bad)
		}
	}
}
