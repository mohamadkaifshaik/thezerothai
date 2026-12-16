# Engagement counter repair

A post's `likeCount`, `repostCount` and `shareCount` are counters. The likes, reposts and share markers are the truth.
If a counter drifts from its docs (a failed write, a race, an erasure fallback), repair one post at a time with opsctl.
Every command is a dry run unless you pass `--write`, and prints counts only.

| Counter | Command | Counts |
|---|---|---|
| `likeCount` | `opsctl recount-likes --project P --post POST_ID` | `likes` where `postId == POST_ID` |
| `repostCount` | `opsctl recount-reposts --project P --post POST_ID` | `reposts` where `postId == POST_ID` |
| `shareCount` | `opsctl recount-shares --project P --post POST_ID` | `postShares` where `postId == POST_ID` |
| `replyCount`, `quoteCount` | `opsctl recount-replies` / `recount-quotes` | posts that reply to or quote the post |

## 1. Check

Run the command without `--write`. It prints the stored value as `plain + pending`: on a hot post, part of the count
waits on the post's shards until the next rollup tick. The stored total is what the app shows, so a hot post that only
has pending deltas is in step, not wrong.

## 2. Repair

Run it again with `--write`. One transaction sets the field to the count and drains the field's shards, so the next
rollup fold adds nothing on top. A like or repost that lands between the count and the write leaves the counter off by
one: run the command again and it converges.

## 3. Cost

One aggregation (one read per 1,000 docs counted) plus the post and its shards. A write is one post update plus one per
non-zero shard. Repair posts one at a time; there is no bulk mode for these counters.

## Deleted posts

The `post_delete` job deletes a post's likes and, in the same batch, removes the post's id from each liker's
`userLikes.recent`, so a deleted post no longer holds a slot in their recent likes. It does not touch counters: the
counter was deleted with the post.
