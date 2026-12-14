package moderation

import "testing"

func TestReportPriority_MatchesCaseSeverity(t *testing.T) {
	cases := []struct {
		r    Reason
		age  ReporterAge
		want string
	}{
		{ReasonSpam, ReporterOlder, "normal"},
		{ReasonSelfHarm, ReporterOlder, "urgent"},
		{ReasonSelfHarm, ReporterUnderWeek, "high"},
		{ReasonCredibleThreat, ReporterUnderDay, "high"},
		{ReasonChildSafety, ReporterUnderDay, "urgent"},
		{ReasonChildSafety, ReporterOlder, "urgent"},
	}
	for _, c := range cases {
		if got := reportPriority(c.r, c.age); got != c.want {
			t.Errorf("reportPriority(%s, %s) = %s, want %s", c.r, c.age, got, c.want)
		}
	}
}
