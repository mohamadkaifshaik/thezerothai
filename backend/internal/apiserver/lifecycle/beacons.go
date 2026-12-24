// beacons.go joins beacons to the account-lifecycle registry: the `beacons` Eraser step (the user's organised
// beacons with their participant docs, then the participant docs and membership rows of the user; none of it is removed
// by deleting users/{uid}) and the `beacons` export section (organised beacons and memberships). Both are registered
// whether or not FEATURE_BEACONS is on, because documents outlive the flag. The step is appended after `communities`:
// its name is persisted in deletionJob.step, so it never joins another module's checkpoint.
package lifecycle

import (
	"context"
	"io"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/beacons"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// BeaconsEraserStep is the beacons step (step "beacons"): BeforeIdentity, after communities.
func BeaconsEraserStep(e *beacons.Eraser) identity.StepEraser {
	return eraserStep[beacons.Checkpoint]{name: "beacons", purge: e.PurgeUser}
}

// beaconsSection is the export's `beacons` section: the embedded beacons.Exporter streams one JSON value to w.
type beaconsSection struct{ *beacons.Exporter }

func (beaconsSection) Name() string { return "beacons" }

func (s beaconsSection) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	return s.ExportUser(ctx, uid, w)
}

// RegisterBeaconsLifecycle registers the beacons step and export section on l. Call it after
// RegisterCommunitiesLifecycle (Lifecycle always runs the identity step last). events tells the people going to the
// account's plans that are still to come (nil tells nobody).
func RegisterBeaconsLifecycle(l *identity.Lifecycle, repo *beacons.FirestoreRepo, events beacons.Events, maxOpenSpots int) error {
	eraser := beacons.NewEraser(repo).WithNotices(repo, events, maxOpenSpots, time.Now)
	if err := l.RegisterEraser(identity.BeforeIdentity, BeaconsEraserStep(eraser)); err != nil {
		return err
	}
	return l.RegisterExportSection(beaconsSection{beacons.NewExporter(repo)})
}
