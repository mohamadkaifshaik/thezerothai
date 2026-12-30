package apiserver

import (
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
)

// TestFeatureRegistry_IncludesPlusSales: FEATURE_PLUS_SALES reaches the registry Build wires under the name the billing
// service's sales gate asks for; unset sells to nobody, and an allowlist sells to its members only.
func TestFeatureRegistry_IncludesPlusSales(t *testing.T) {
	for _, k := range []string{"FEATURE_PLUS_SALES", "FEATURE_PLUS_SALES_ALLOWLIST", "FEATURE_PLUS_SALES_PERCENT"} {
		t.Setenv(k, "")
	}
	cfg, err := config.Load()
	if err != nil {
		t.Fatalf("config.Load: %v", err)
	}
	if cfg.FeaturePlusSales.Name != plusSalesFlag {
		t.Fatalf("config flag name %q != plusSalesFlag %q", cfg.FeaturePlusSales.Name, plusSalesFlag)
	}
	if reg := featureRegistry(cfg); reg.Enabled("uid-a", plusSalesFlag) || !reg.GloballyOff(plusSalesFlag) {
		t.Error("plus_sales must be off for everyone while unset")
	}
	t.Setenv("FEATURE_PLUS_SALES", "allowlist")
	t.Setenv("FEATURE_PLUS_SALES_ALLOWLIST", "uid-a")
	if cfg, err = config.Load(); err != nil {
		t.Fatalf("config.Load: %v", err)
	}
	reg := featureRegistry(cfg)
	if !reg.Enabled("uid-a", plusSalesFlag) || reg.Enabled("uid-z", plusSalesFlag) {
		t.Error("plus_sales should be on for uid-a only")
	}
}
