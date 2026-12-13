package moderation

import "testing"

func TestReasonIsUrgent(t *testing.T) {
	for _, r := range []Reason{ReasonSelfHarm, ReasonIllegal, ReasonViolence} {
		if !r.IsUrgent() {
			t.Errorf("%s should be urgent", r)
		}
	}
	for _, r := range []Reason{ReasonSpam, ReasonHarassment, ReasonHate, ReasonSexual, ReasonImpersonation, ReasonOther} {
		if r.IsUrgent() {
			t.Errorf("%s should not be urgent", r)
		}
	}
}
