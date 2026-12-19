// wiring.go adapts graph and posts to identity's consumer-side StepEraser / ExportSection interfaces
// (the BlockChecker pattern): identity cannot import graph (import cycle) or posts, so the checkpoint
// encoding lives here. A step's checkpoint is the JSON of its module's own Checkpoint struct.
package lifecycle

import (
	"context"
	"encoding/json"
	"fmt"
	"io"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/engagement"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// eraserStep adapts a module Eraser with a typed Checkpoint to identity.StepEraser.
type eraserStep[C any] struct {
	name  string
	purge func(ctx context.Context, uid string, cp C) (C, bool, error)
}

func (s eraserStep[C]) Name() string { return s.name }

func (s eraserStep[C]) Run(ctx context.Context, uid string, raw []byte) ([]byte, bool, error) {
	var cp C
	if len(raw) > 0 {
		if err := json.Unmarshal(raw, &cp); err != nil {
			return nil, false, fmt.Errorf("apiserver: decode %s checkpoint: %w", s.name, err)
		}
	}
	next, done, err := s.purge(ctx, uid, cp)
	if err != nil {
		return nil, false, err
	}
	out, err := json.Marshal(next)
	if err != nil {
		return nil, false, fmt.Errorf("apiserver: encode %s checkpoint: %w", s.name, err)
	}
	return out, done, nil
}

// PostsEraserStep is the posts step (step "posts"): it runs first, before graph.
func PostsEraserStep(e posts.Eraser) identity.StepEraser {
	return eraserStep[posts.Checkpoint]{name: "posts", purge: e.PurgeUser}
}

// GraphEraserStep is the graph step (step "graph").
func GraphEraserStep(e graph.Eraser) identity.StepEraser {
	return eraserStep[graph.Checkpoint]{name: "graph", purge: e.PurgeUser}
}

// MediaEraserStep is the media step (step "media"): it runs after posts and graph and before identity.
func MediaEraserStep(p *media.Purger) identity.StepEraser {
	return eraserStep[media.Checkpoint]{name: "media", purge: p.PurgeUser}
}

// NotificationsEraserStep is the notifications step (step "notifications"): devices and their token
// index, the user's own rows, and rows in other users' lists that name the user. It runs after graph, before identity.
func NotificationsEraserStep(e notifications.Eraser) identity.StepEraser {
	return eraserStep[notifications.Checkpoint]{name: "notifications", purge: e.PurgeUser}
}

// graphExporter is the one method of graph's repo the export section needs.
type graphExporter interface {
	ExportUser(ctx context.Context, uid string) (graph.Export, error)
}

// graphSection is the export's `graph` section: graph.ExportUser's struct as JSON (never blockedBy).
type graphSection struct{ g graphExporter }

func (graphSection) Name() string { return "graph" }

func (s graphSection) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	data, err := s.g.ExportUser(ctx, uid)
	if err != nil {
		return err
	}
	if err := json.NewEncoder(w).Encode(data); err != nil {
		return fmt.Errorf("apiserver: write graph section: %w", err)
	}
	return nil
}

// postsSection is the export's `posts` section: posts.Exporter already streams one JSON value to w.
type postsSection struct{ x posts.Exporter }

func (postsSection) Name() string { return "posts" }

func (s postsSection) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	return s.x.ExportUser(ctx, uid, w)
}

// WriteSectionPage implements identity.PagedExportSection (audit P1-4): one page of posts.PagedExporter, its cursor as
// JSON. An Exporter that cannot page (a test fake) writes the whole section in one call.
func (s postsSection) WriteSectionPage(ctx context.Context, uid string, checkpoint []byte, w io.Writer) ([]byte, bool, error) {
	px, ok := s.x.(posts.PagedExporter)
	if !ok {
		return wholeSectionPage(ctx, s, uid, checkpoint, w)
	}
	return sectionPage(ctx, "posts", uid, checkpoint, w, px.ExportUserPage)
}

// PostsExportSection is the `posts` export section over e (RegisterLifecycleModules registers it; the chained export
// integration test registers it alone).
func PostsExportSection(e posts.Exporter) identity.ExportSection { return postsSection{e} }

// sectionPage runs one page of a module's paged exporter whose cursor is the typed C, decoding and encoding the cursor as
// JSON (the checkpoint identity saves on exports/{id}). A nil or empty checkpoint is the zero cursor (the start).
func sectionPage[C any](ctx context.Context, name, uid string, raw []byte, w io.Writer,
	page func(ctx context.Context, uid string, cur C, w io.Writer) (C, bool, error)) ([]byte, bool, error) {
	var cur C
	if len(raw) > 0 {
		if err := json.Unmarshal(raw, &cur); err != nil {
			return nil, false, fmt.Errorf("apiserver: decode %s export checkpoint: %w", name, err)
		}
	}
	next, done, err := page(ctx, uid, cur, w)
	if err != nil || done {
		return nil, done, err
	}
	out, err := json.Marshal(next)
	if err != nil {
		return nil, false, fmt.Errorf("apiserver: encode %s export checkpoint: %w", name, err)
	}
	return out, false, nil
}

// wholeSectionPage is the page of a section that cannot page: the whole section, done in one call.
func wholeSectionPage(ctx context.Context, s identity.ExportSection, uid string, checkpoint []byte, w io.Writer) ([]byte, bool, error) {
	if len(checkpoint) > 0 {
		return nil, false, fmt.Errorf("apiserver: export section %s cannot resume from a checkpoint", s.Name())
	}
	if err := s.WriteSection(ctx, uid, w); err != nil {
		return nil, false, err
	}
	return nil, true, nil
}

// notificationsSection is the export's `notifications` section: notifications.Exporter streams one JSON value to w
// (rows and device platforms, never tokens).
type notificationsSection struct{ x notifications.Exporter }

func (notificationsSection) Name() string { return "notifications" }

func (s notificationsSection) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	return s.x.ExportUser(ctx, uid, w)
}

// RegisterLifecycleModules registers every module's Eraser and export section on l, in deletion order.
// Later slices (engagement, reports) add their lines here, before the identity step, which Lifecycle
// always runs last.
func RegisterLifecycleModules(l *identity.Lifecycle, postsRepo *posts.FirestoreRepo, graphRepo *graph.FirestoreRepo, mediaPurger *media.Purger, notifRepo *notifications.FirestoreRepo) error {
	for _, e := range []identity.StepEraser{PostsEraserStep(postsRepo), GraphEraserStep(graphRepo), MediaEraserStep(mediaPurger), NotificationsEraserStep(notifRepo)} {
		if err := l.RegisterEraser(identity.BeforeIdentity, e); err != nil {
			return err
		}
	}
	for _, s := range []identity.ExportSection{graphSection{graphRepo}, postsSection{postsRepo}, mediaPurger, notificationsSection{notifRepo}} {
		if err := l.RegisterExportSection(s); err != nil {
			return err
		}
	}
	return nil
}

// followRequestsExporter is the one method of graph's repo the `follow_requests` export section needs.
type followRequestsExporter interface {
	ExportRequests(ctx context.Context, uid string) (graph.RequestsExport, error)
}

// followRequestsSection is the export's `follow_requests` section: {sent, received}, newest first.
type followRequestsSection struct{ g followRequestsExporter }

func (followRequestsSection) Name() string { return "follow_requests" }

func (s followRequestsSection) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	data, err := s.g.ExportRequests(ctx, uid)
	if err != nil {
		return err
	}
	if err := json.NewEncoder(w).Encode(data); err != nil {
		return fmt.Errorf("apiserver: write follow_requests section: %w", err)
	}
	return nil
}

// FollowRequestsEraserStep is the follow_requests step (step "follow_requests"): BeforeIdentity, after
// bookmarks. It has its own checkpoint type: step names are persisted in deletionJob.step, so it never joins graph's.
func FollowRequestsEraserStep(e *graph.RequestEraser) identity.StepEraser {
	return eraserStep[graph.RequestCheckpoint]{name: "follow_requests", purge: e.PurgeUser}
}

// RegisterFollowRequestsLifecycle registers the follow_requests step and export section on l, whether or not
// FEATURE_PRIVATE_ACCOUNTS is on (documents outlive the flag). Call it after RegisterBookmarkLifecycle (Lifecycle
// always runs the identity step last).
func RegisterFollowRequestsLifecycle(l *identity.Lifecycle, repo *graph.FirestoreRepo) error {
	if err := l.RegisterEraser(identity.BeforeIdentity, FollowRequestsEraserStep(graph.NewRequestEraser(repo))); err != nil {
		return err
	}
	return l.RegisterExportSection(followRequestsSection{repo})
}

// Registration order is persisted in account-erasure checkpoints.
func RegisterContentLifecycle(lifecycle *identity.Lifecycle, fsClient *firestore.Client, postsRepo *posts.FirestoreRepo, graphRepo *graph.FirestoreRepo, mediaPurger *media.Purger, notifRepo *notifications.FirestoreRepo, engagementRepo *engagement.FirestoreRepo, moderationRepo *moderation.FirestoreRepo, identityRepo *identity.FirestoreRepo) error {
	if err := RegisterLifecycleModules(lifecycle, postsRepo, graphRepo, mediaPurger, notifRepo); err != nil {
		return fmt.Errorf("account lifecycle registry: %w", err)
	}
	if err := RegisterEngagementLifecycle(lifecycle, engagementRepo); err != nil {
		return fmt.Errorf("engagement lifecycle registry: %w", err)
	}
	if err := RegisterArticleLifecycle(lifecycle, fsClient); err != nil {
		return fmt.Errorf("articles lifecycle registry: %w", err)
	}
	if err := RegisterModerationLifecycle(lifecycle, moderationRepo, identityRepo); err != nil {
		return fmt.Errorf("moderation lifecycle registry: %w", err)
	}
	// scheduled posts: the erase step and export section are registered whether or not
	// FEATURE_SCHEDULED_POSTS is on, because documents outlive the flag; the step runs after reports, before identity.
	if err := RegisterScheduledLifecycle(lifecycle, postsRepo); err != nil {
		return fmt.Errorf("scheduled lifecycle registry: %w", err)
	}
	// bookmarks: the erase step and export section are registered whether or not FEATURE_BOOKMARKS is
	// on; the step runs after scheduled, before identity.
	if err := RegisterBookmarkLifecycle(lifecycle, engagementRepo); err != nil {
		return fmt.Errorf("bookmarks lifecycle registry: %w", err)
	}
	// follow_requests: the erase step and export section are registered whether or not
	// FEATURE_PRIVATE_ACCOUNTS is on; the step runs after bookmarks, before identity.
	if err := RegisterFollowRequestsLifecycle(lifecycle, graphRepo); err != nil {
		return fmt.Errorf("follow_requests lifecycle registry: %w", err)
	}
	return nil
}
