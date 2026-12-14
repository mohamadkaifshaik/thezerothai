package main

import (
	"context"
	"errors"
	"fmt"
	"io"
)

// mediaUnscreenedCounter is *media.FirestoreRepo's CountUnscreened.
type mediaUnscreenedCounter interface {
	CountUnscreened(ctx context.Context) (int64, error)
}

// countUnscreenedMedia is `opsctl count-unscreened-media` (read-only, media audit M-20): how many media documents are
// still READY_UNSCREENED. Nothing writes that status now; once it prints 0 in every project, the read paths that still
// accept it (media's status mapping, posts' attach checks, ResolveAvatar) can drop it.
func countUnscreenedMedia(ctx context.Context, b *backends, out io.Writer) error {
	if b.mediaUnscreened == nil {
		return errors.New("count-unscreened-media: no media repo configured")
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	n, err := b.mediaUnscreened.CountUnscreened(cctx)
	if err != nil {
		return fmt.Errorf("count-unscreened-media: %w", err)
	}
	fmt.Fprintf(out, "count-unscreened-media: ready_unscreened=%d\n", n)
	if n == 0 {
		fmt.Fprintln(out, "none left: READY_UNSCREENED can be removed from the read paths once every project shows 0")
	}
	return nil
}
