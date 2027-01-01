# posts

Writing, reading and managing posts: the composer, threads, drafts, scheduled posts, and the full-screen photo and video viewers.

| | |
|---|---|
| Backend | [posts](../../../../backend/internal/posts/README.md) |
| Feature flags named here | `content_labels`, `drafts`, `gif`, `polls`, `posts`, `reply_audience`, `scheduled_posts`, `transparent_replies` |
| Uses features | [media](../media/README.md), [communities](../communities/README.md), [engagement](../engagement/README.md), [graph](../graph/README.md), [beacons](../beacons/README.md), [premium](../premium/README.md), [onboarding](../onboarding/README.md), [auth](../auth/README.md), [moderation](../moderation/README.md), [search](../search/README.md), [timeline](../timeline/README.md), [settings](../settings/README.md), [rankings](../rankings/README.md), [notifications](../notifications/README.md) |
| Used by | [articles](../articles/README.md), [messages](../messages/README.md), [search](../search/README.md), [settings](../settings/README.md), [engagement](../engagement/README.md), [home](../home/README.md), [profile](../profile/README.md), [communities](../communities/README.md), [media](../media/README.md), [auth](../auth/README.md), [lists](../lists/README.md), [notifications](../notifications/README.md), [premium](../premium/README.md), [timeline](../timeline/README.md), [account](../account/README.md), [moderation](../moderation/README.md), `lib/core`, `lib/shared`, `lib/app` |
| Tests | `app/test/features/posts/` |

## Key files

| Path | Role |
|---|---|
| `data` | `PostsRepository`, drafts, posts that are still waiting to be sent, and polling an open thread |
| `domain` | Text, poll, audience and scheduling rules, shared with the server through `testdata/` |
| `presentation/composer` | Writing. `composer_cubit.dart` is split into parts (`composer_drafts.dart`, `composer_form.dart`, `composer_submit.dart`); `story_answer_fields.dart` is a quote that is the full story of its post; `post_sender.dart` sends in the background after the composer closed. |
| `presentation/thread` | A post with its replies |
| `presentation/drafts` | Unsent posts, and the row of a post that is being sent |
| `presentation/scheduled` | Scheduled posts |
| `presentation/media_viewer` | Photos and videos on the whole screen |
| `presentation/shared`, `presentation/*.dart` | Small shared parts, error texts, the rule for what needs Plus |

<details><summary>RPCs it calls</summary>

- **PostService**: cancelScheduledPost, createPost, deletePost, getPost, getPostCounters, getThread, listScheduledPosts, listSubReplies, publishScheduledPostNow, schedulePost, setReplyHidden, updateScheduledPost

</details>

## How to extend

- **Something new a post can carry:** the draft (`composer_draft.dart`), the composer, `post_sender.dart`, the card in `shared/widgets/post/card/`, and the backend.
- **A new tool in the composer:** a button as in `composer_media_button.dart`, with its state in `composer_state.dart`.

## Watch out

- This feature keeps each cubit in the folder of its screen, not in a `bloc/` folder.
- A send keeps one idempotency key through every retry and restart. Losing it can post twice.
- Drafts and unsent posts belong to one account. Every query filters by user id, and nothing here is logged.
- The post card is not here. It is in `lib/shared/widgets/post/`.
