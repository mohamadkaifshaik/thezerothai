// lifecycle_lists.go joins lists to the account-lifecycle registry: the `lists` Eraser step (the user's own
// lists, then the uid inside other users' lists; none of it is removed by deleting users/{uid}) and the `lists` export
// section (the user's own lists, members named by public id and handle, never by uid). Both are registered whether or not FEATURE_LISTS is on, because
// documents outlive the flag. The step is appended after `messaging`: its name is persisted in deletionJob.step, so it never
// joins another module's checkpoint.
package lifecycle

import (
	"context"
	"io"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/lists"
)

// ListsEraserStep is the lists step (step "lists"): BeforeIdentity, after messaging.
func ListsEraserStep(e *lists.Eraser) identity.StepEraser {
	return eraserStep[lists.Checkpoint]{name: "lists", purge: e.PurgeUser}
}

// listsSection is the export's `lists` section: the embedded lists.Exporter streams one JSON value to w.
type listsSection struct{ *lists.Exporter }

func (listsSection) Name() string { return "lists" }

func (s listsSection) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	return s.ExportUser(ctx, uid, w)
}

// RegisterListsLifecycle registers the lists step and export section on l. Call it after RegisterMessagingLifecycle
// (Lifecycle always runs the identity step last). people names the members of the user's own lists (identity's repo: every
// account status). handles and social feed the `lists_member_of` part: owner handles and the user's own follows.
func RegisterListsLifecycle(l *identity.Lifecycle, repo *lists.FirestoreRepo, people lists.PeopleSource, handles lists.HandleSource, social lists.SocialSource) error {
	if err := l.RegisterEraser(identity.BeforeIdentity, ListsEraserStep(lists.NewEraser(repo))); err != nil {
		return err
	}
	return l.RegisterExportSection(listsSection{lists.NewExporter(repo, people).WithMembership(repo, handles, social).WithFollows(repo)})
}
