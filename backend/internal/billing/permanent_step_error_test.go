package billing

import (
	"errors"
	"testing"
)

// TestPermanentStepError (audit P2-10): the deletion step's ownership error still matches ErrOwnership and carries
// identity's PermanentStepError marker, so the deletion quarantines the step instead of retrying it forever.
func TestPermanentStepError(t *testing.T) {
	var err error = permanentStepError{ErrOwnership}
	if !errors.Is(err, ErrOwnership) {
		t.Error("errors.Is(err, ErrOwnership) = false")
	}
	var marker interface{ PermanentStepError() }
	if !errors.As(err, &marker) {
		t.Error("the error does not carry the PermanentStepError marker")
	}
	if err.Error() != ErrOwnership.Error() {
		t.Errorf("Error() = %q", err.Error())
	}
}
