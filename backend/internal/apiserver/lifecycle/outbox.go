// outbox.go registers the outbox module's lifecycle step on the identity Lifecycle.
package lifecycle

import (
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
)

// OutboxEraserStep is the outbox step (step "outbox"): the user's pending work items (uid ==). Appended BeforeIdentity
// after beacons; dropping them is safe because the same deletion removes what they would have cleaned up.
func OutboxEraserStep(ob *outbox.Outbox) identity.StepEraser {
	return eraserStep[outbox.Checkpoint]{name: "outbox", purge: ob.PurgeUser}
}

// RegisterOutboxLifecycle registers the outbox step. There is no export section: an item is an operational pointer
// (kind, the post id, the uid, attempts), not user content. Call it after RegisterBeaconsLifecycle.
func RegisterOutboxLifecycle(l *identity.Lifecycle, ob *outbox.Outbox) error {
	return l.RegisterEraser(identity.BeforeIdentity, OutboxEraserStep(ob))
}
