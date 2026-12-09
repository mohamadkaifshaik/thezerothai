// billing.go registers the billing module's erasure step and export section on the identity Lifecycle.
package lifecycle

import (
	"github.com/dzeroth/dzeroth/backend/internal/billing"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

func RegisterBillingLifecycle(l *identity.Lifecycle, bindings *billing.FirestoreBindings) error {
	if err := l.RegisterEraser(identity.BeforeIdentity, bindings); err != nil {
		return err
	}
	return l.RegisterExportSection(bindings)
}
