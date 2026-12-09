// engagement.go registers the engagement module's lifecycle step and export section on the identity Lifecycle.
package lifecycle

import (
	"context"
	"io"

	"github.com/dzeroth/dzeroth/backend/internal/engagement"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// EngagementEraserStep is the engagement step (step "engagement"): the user's likes and reposts
// with their counters, then userLikes/{uid}. It runs after the posts step (the user's own REPOST posts are gone)
// and before identity.
func EngagementEraserStep(e engagement.Eraser) identity.StepEraser {
	return eraserStep[engagement.Checkpoint]{name: "engagement", purge: e.PurgeUser}
}

// engagementSection is the export's `engagement` section: engagement.Exporter already streams one JSON value.
type engagementSection struct{ x engagement.Exporter }

func (engagementSection) Name() string { return "engagement" }

func (s engagementSection) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	return s.x.ExportUser(ctx, uid, w)
}

// RegisterEngagementLifecycle registers the engagement step and export section on l. Call it after
// RegisterLifecycleModules (Lifecycle always runs the identity step last).
func RegisterEngagementLifecycle(l *identity.Lifecycle, repo *engagement.FirestoreRepo) error {
	if err := l.RegisterEraser(identity.BeforeIdentity, EngagementEraserStep(repo)); err != nil {
		return err
	}
	return l.RegisterExportSection(engagementSection{repo})
}
