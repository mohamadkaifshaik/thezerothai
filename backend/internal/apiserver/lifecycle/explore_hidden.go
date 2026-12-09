// lifecycle_explore_hidden.go joins the Explore "Not interested" records to the account-lifecycle registry: the
// `explore_hidden` Eraser step (users/{uid}/exploreHidden is a subcollection, which deleting users/{uid} does not remove;
// the step then deletes other users' records whose authorId is the deleted uid) and the `explore_hidden` export section
// (post id and time per row, never the post's content or its author). Both are
// registered whether or not FEATURE_EXPLORE_FEED is on, because documents outlive the flag. The step is appended last
// (after keys): its name is persisted in deletionJob.step, so it never joins another module's checkpoint.
package lifecycle

import (
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/search"
)

// ExploreHiddenEraserStep is the explore_hidden step (step "explore_hidden"): BeforeIdentity, last (after keys).
func ExploreHiddenEraserStep(e *search.HiddenEraser) identity.StepEraser {
	return eraserStep[search.HiddenCheckpoint]{name: "explore_hidden", purge: e.PurgeUser}
}

// RegisterExploreHiddenLifecycle registers the explore_hidden step and export section on l. Call it after
// RegisterKeysLifecycle (Lifecycle always runs the identity step last); search.HiddenExporter is itself the export section.
func RegisterExploreHiddenLifecycle(l *identity.Lifecycle, repo search.HiddenLifecycleStore) error {
	if err := l.RegisterEraser(identity.BeforeIdentity, ExploreHiddenEraserStep(search.NewHiddenEraser(repo))); err != nil {
		return err
	}
	return l.RegisterExportSection(search.NewHiddenExporter(repo))
}
