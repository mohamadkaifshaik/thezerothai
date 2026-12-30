package billing

import (
	"context"
	"errors"
	"log/slog"
	"sync/atomic"

	"cloud.google.com/go/firestore"
)

// CustomerDeleter deletes the payment provider's own record of a customer. A record that is already gone is success.
type CustomerDeleter interface {
	DeleteCustomer(context.Context, Binding) error
}

// bindingSource reads the binding of an account that is being deleted (FirestoreBindings.BindingForErasure).
type bindingSource interface {
	BindingForErasure(ctx context.Context, uid string) (Binding, error)
}

// CustomerEraser is the deletion step that removes the person's record at the payment provider (founder decision
// 2026-12-30). It must run before billing_bindings: the binding is the only place that knows the provider's customer ID,
// so a failed call leaves it in place for the retry. It does not cancel a store subscription; only the person can, in
// the store.
type CustomerEraser struct {
	bindings bindingSource
	log      *slog.Logger
	deleter  atomic.Pointer[CustomerDeleter]
}

func NewCustomerEraser(bindings bindingSource, log *slog.Logger) *CustomerEraser {
	return &CustomerEraser{bindings: bindings, log: log}
}

// Bind sets the provider once billing is wired: the deletion steps are registered before it. Nil means billing is not
// configured, and Run then skips the provider with a warning.
func (e *CustomerEraser) Bind(d CustomerDeleter) {
	if d != nil {
		e.deleter.Store(&d)
	}
}

// Name is persisted in deletion jobs: never rename it.
func (*CustomerEraser) Name() string { return "billing_provider_customer" }

// Run deletes the customer. An account that never had a binding has none. Every provider failure is retryable and keeps
// the binding; the log line carries the outcome only.
func (e *CustomerEraser) Run(ctx context.Context, uid string, _ []byte) ([]byte, bool, error) {
	b, err := e.bindings.BindingForErasure(ctx, uid)
	switch {
	case errors.Is(err, ErrNotFound):
		return nil, true, nil
	case errors.Is(err, ErrOwnership):
		return nil, false, permanentStepError{ErrOwnership}
	case err != nil:
		return nil, false, err
	}
	d := e.deleter.Load()
	if d == nil {
		// Never blocks the deletion: a server without the provider's key could not finish it on any retry.
		e.outcome(ctx, slog.LevelWarn, "skipped")
		return nil, true, nil
	}
	if err := (*d).DeleteCustomer(ctx, b); err != nil {
		e.outcome(ctx, slog.LevelWarn, "retry")
		return nil, false, err
	}
	e.outcome(ctx, slog.LevelInfo, "deleted")
	return nil, true, nil
}

func (e *CustomerEraser) outcome(ctx context.Context, level slog.Level, outcome string) {
	if e.log != nil {
		e.log.LogAttrs(ctx, level, "billing_customer_delete", slog.String("outcome", outcome))
	}
}

// BindingForErasure reads uid's binding whatever the account's status is: LookupBinding answers only for an ACTIVE
// account, and this one is being deleted. ErrNotFound when there is none, ErrOwnership when it is not uid's own.
func (r *FirestoreBindings) BindingForErasure(ctx context.Context, uid string) (Binding, error) {
	if r.client == nil || !validUID(uid) {
		return Binding{}, ErrInvalidInput
	}
	var b Binding
	err := r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		d, err := r.readBinding(tx, uid)
		if err != nil {
			return err
		}
		b = Binding(d.bindingDocument)
		return nil
	}, firestore.ReadOnly)
	switch {
	case err == nil:
		return b, nil
	case errors.Is(err, ErrNotFound):
		return Binding{}, ErrNotFound
	case errors.Is(err, ErrOwnership):
		return Binding{}, ErrOwnership
	}
	return Binding{}, ErrUnavailable
}
