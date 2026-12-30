// billing.go registers the billing module's erasure step and export section on the identity Lifecycle.
package lifecycle

import (
	"github.com/dzeroth/dzeroth/backend/internal/billing"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// RegisterBillingLifecycle registers the provider's customer record first (step "billing_provider_customer"), then the
// binding (step "billing_bindings"): only the binding knows the provider's customer ID.
func RegisterBillingLifecycle(l *identity.Lifecycle, bindings *billing.FirestoreBindings, customer *billing.CustomerEraser) error {
	if err := l.RegisterEraser(identity.BeforeIdentity, customer); err != nil {
		return err
	}
	if err := l.RegisterEraser(identity.BeforeIdentity, bindings); err != nil {
		return err
	}
	return l.RegisterExportSection(bindings)
}
