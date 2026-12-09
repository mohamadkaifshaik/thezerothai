// lifecycle_moderation.go joins the moderation module to the account-lifecycle registry: the reports
// Eraser step (anonymise the reports the account filed) and the `reports` export section (the reports the account
// filed, never reports about it; a reported account is named by public id and handle, never by uid). Kept apart from
// RegisterLifecycleModules so slices that add their own lines there do not collide with this one.
package lifecycle

import (
	"context"
	"io"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
)

// ReportsEraserStep is the reports step (step "reports"): it runs with the other module steps, before
// the identity step.
func ReportsEraserStep(e moderation.Eraser) identity.StepEraser {
	return eraserStep[moderation.Checkpoint]{name: "reports", purge: e.PurgeReporter}
}

// reportsSection is the export's `reports` section: moderation.Exporter already streams one JSON value to w.
type reportsSection struct{ x moderation.Exporter }

func (reportsSection) Name() string { return "reports" }

func (s reportsSection) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	return s.x.ExportUser(ctx, uid, w)
}

// RegisterModerationLifecycle registers the reports step and export section on l. Call it after
// RegisterLifecycleModules (Lifecycle always runs the identity step last). people names the reported accounts in the
// export (identity's repo: every account status).
func RegisterModerationLifecycle(l *identity.Lifecycle, repo *moderation.FirestoreRepo, people moderation.ProfileReader) error {
	if err := l.RegisterEraser(identity.BeforeIdentity, ReportsEraserStep(repo)); err != nil {
		return err
	}
	return l.RegisterExportSection(reportsSection{moderation.NewReportExporter(repo, people)})
}
