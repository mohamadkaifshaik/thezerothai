// messaging.go joins direct messages to the account-lifecycle registry: the `messaging` Eraser
// step (conversations, their messages and commit records, and users/{uid}/dmInbox, dmRequests and dmWelcomes, none of
// which deleting users/{uid} removes) and the `messages` export section (own messages in full, received ones as time and
// "received", an encrypted message as direction, time, state and encrypted only, no peer uid, F5; commit records and
// welcomes are opaque MLS records and are not exported). Both are registered whether or not FEATURE_MESSAGING is on,
// because documents outlive the flag. The step is appended after `follow_requests`: its name is persisted in
// deletionJob.step, so it never joins another module's checkpoint.
package lifecycle

import (
	"context"
	"io"
	"log/slog"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/messaging"
)

// messagingStep adapts messaging.Eraser (whose checkpoint is already opaque bytes) to identity.StepEraser.
type messagingStep struct{ e messaging.Eraser }

func (messagingStep) Name() string { return "messaging" }

func (s messagingStep) Run(ctx context.Context, uid string, checkpoint []byte) ([]byte, bool, error) {
	return s.e.PurgeUser(ctx, uid, checkpoint)
}

// messagesSection is the export's `messages` section: messaging.Exporter streams one JSON value to w.
type messagesSection struct{ x messaging.Exporter }

func (messagesSection) Name() string { return "messages" }

func (s messagesSection) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	return s.x.ExportUser(ctx, uid, w)
}

// WriteSectionPage implements identity.PagedExportSection (audit P1-4): a batch of conversations of
// messaging.PagedExporter, its cursor as JSON. An Exporter that cannot page (a test fake) writes the whole section.
func (s messagesSection) WriteSectionPage(ctx context.Context, uid string, checkpoint []byte, w io.Writer) ([]byte, bool, error) {
	px, ok := s.x.(messaging.PagedExporter)
	if !ok {
		return wholeSectionPage(ctx, s, uid, checkpoint, w)
	}
	return sectionPage(ctx, "messages", uid, checkpoint, w, px.ExportUserPage)
}

// MessagingEraserStep is the messaging step (step "messaging"): BeforeIdentity, after follow_requests.
func MessagingEraserStep(repo *messaging.FirestoreRepo, files messaging.ArchiveFiles, log *slog.Logger) identity.StepEraser {
	return messagingStep{messaging.NewEraser(repo, files, log)}
}

// RegisterMessagingLifecycle registers the messaging step and the messages export section on l. Call it after
// RegisterFollowRequestsLifecycle (Lifecycle always runs the identity step last). handles resolves the peers' current
// handles for the export (identity.Directory); social is the caller-side graph (graph.Service) that tells it which peers blocked the caller.
func RegisterMessagingLifecycle(l *identity.Lifecycle, repo *messaging.FirestoreRepo, handles messaging.HandleSource, social messaging.Social, files messaging.ArchiveFiles, log *slog.Logger) error {
	if err := l.RegisterEraser(identity.BeforeIdentity, MessagingEraserStep(repo, files, log)); err != nil {
		return err
	}
	return l.RegisterExportSection(messagesSection{messaging.NewExporter(repo, handles, social)})
}
