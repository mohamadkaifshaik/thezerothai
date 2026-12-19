package main

import (
	"context"
	"errors"
	"fmt"
	"io"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// recountEngagementUsage documents `opsctl recount-likes` and `opsctl recount-reposts` (engagement audit E-05).
const recountEngagementUsage = `  opsctl recount-likes   --project P --post POST_ID [--write]
  opsctl recount-reposts --project P --post POST_ID [--write]
                          (repairs posts/{id}.likeCount / repostCount from count() of the post's likes / reposts docs; dry
                          run unless --write. The stored value is the plain field plus the deltas a hot post still has
                          pending on its shards; --write sets the field and drains those shards in one transaction. Use it
                          after an engagement counter alert or a suspected drift; it prints counts only)
`

// engagementDocCounter is engagement's count() of a post's likes and reposts docs (*engagement.FirestoreRepo).
type engagementDocCounter interface {
	CountLikes(ctx context.Context, postID string) (int64, error)
	CountReposts(ctx context.Context, postID string) (int64, error)
}

// recountEngagementCommand maps the two command names to the counter they repair and the label they print.
var recountEngagementCommand = map[string]struct {
	which posts.EngagementCount
	label string
}{
	"recount-likes":   {posts.EngagementLikes, "like_count"},
	"recount-reposts": {posts.EngagementReposts, "repost_count"},
}

// recountEngagement is `opsctl recount-likes|recount-reposts`: the stored counter (plain field + pending shard deltas),
// the count of docs, and with write the stored value set to the count (one transaction that also drains the shards).
// A like committed between the count and the write is off by one; re-running converges. Reads: the post and its shards
// (one GetAll) and one aggregation; writes: none when in step.
func recountEngagement(ctx context.Context, b *backends, cmd, postID string, write bool, out io.Writer) error {
	rc, ok := recountEngagementCommand[cmd]
	if !ok {
		return fmt.Errorf("unknown recount command %q", cmd)
	}
	if !postIDRe.MatchString(postID) {
		return usageErr("--post must be a 19-digit post id")
	}
	if b.engagementDocs == nil || b.engagementCounts == nil {
		return fmt.Errorf("%s is not wired", cmd)
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	stored, found, err := b.engagementCounts.StoredEngagementCount(cctx, postID, rc.which)
	if err != nil {
		return err
	}
	if !found {
		return fmt.Errorf("post %s not found", postID)
	}
	var counted int64
	if rc.which == posts.EngagementLikes {
		counted, err = b.engagementDocs.CountLikes(cctx, postID)
	} else {
		counted, err = b.engagementDocs.CountReposts(cctx, postID)
	}
	if err != nil {
		return err
	}
	fmt.Fprintf(out, "post %s: %s=%d (plain %d + pending %d) counted=%d\n", postID, rc.label, stored.Total(), stored.Plain, stored.Pending, counted)
	switch {
	case stored.Total() == counted:
		fmt.Fprintln(out, "in step: nothing to write")
		return nil
	case !write:
		fmt.Fprintf(out, "dry-run: would set %s to %d (re-run with --write)\n", rc.label, counted)
		return nil
	}
	if err := b.engagementCounts.SetEngagementCount(cctx, postID, rc.which, counted); err != nil {
		if errors.Is(err, posts.ErrNotFound) {
			return fmt.Errorf("post %s not found", postID)
		}
		return err
	}
	fmt.Fprintf(out, "set %s to %d\n", rc.label, counted)
	return nil
}
