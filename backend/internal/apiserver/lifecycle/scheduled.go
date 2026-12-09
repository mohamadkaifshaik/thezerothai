// lifecycle_scheduled.go joins scheduled posts to the account-lifecycle registry: the `scheduled`
// Eraser step (users/{uid}/scheduled is a subcollection, which deleting users/{uid} does not remove) and the
// `scheduled` export section (every document, with the draft wherever one is still held). Kept apart from
// RegisterLifecycleModules, like lifecycle_moderation.go, because the step runs after the existing ones.
package lifecycle

import (
	"context"
	"io"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// ScheduledEraserStep is the scheduled step (step "scheduled"): it is registered BeforeIdentity after the
// existing steps, as engagement and reports are.
func ScheduledEraserStep(e *posts.ScheduledEraser) identity.StepEraser {
	return eraserStep[posts.ScheduledCheckpoint]{name: "scheduled", purge: e.PurgeUser}
}

// scheduledExporter is the one method of posts.ScheduledExporter the export section needs.
type scheduledExporter interface {
	ExportUser(ctx context.Context, uid string, w io.Writer) error
}

// scheduledSection is the export's `scheduled` section: posts.ScheduledExporter streams one JSON value to w.
type scheduledSection struct{ x scheduledExporter }

func (scheduledSection) Name() string { return "scheduled" }

func (s scheduledSection) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	return s.x.ExportUser(ctx, uid, w)
}

// RegisterScheduledLifecycle registers the scheduled step and export section on l. Call it after
// RegisterModerationLifecycle (Lifecycle always runs the identity step last).
func RegisterScheduledLifecycle(l *identity.Lifecycle, repo *posts.FirestoreRepo) error {
	if err := l.RegisterEraser(identity.BeforeIdentity, ScheduledEraserStep(posts.NewScheduledEraser(repo))); err != nil {
		return err
	}
	return l.RegisterExportSection(scheduledSection{posts.NewScheduledExporter(repo)})
}
