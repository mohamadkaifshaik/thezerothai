package lifecycle

import (
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/stories"
)

// RegisterStoriesLifecycle registers the Full Story step and export section (step "stories"): it withdraws the user's
// votes and reports (storyNodeVotes, the node counters adjusted), deletes the context notes they wrote (storyNodes, with
// every vote on them) and clears creatorId on the stories they opened. Shared stories stay: other people's notes are
// theirs. Appended after every existing step (step names are persisted in running deletion jobs).
func RegisterStoriesLifecycle(l *identity.Lifecycle, s *stories.Lifecycle) error {
	if err := l.RegisterEraser(identity.BeforeIdentity, s); err != nil {
		return err
	}
	return l.RegisterExportSection(s)
}
