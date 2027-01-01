# stories

Full Story: notes that add context to a post, votes on them, and recognition for people who help. Off in every environment.

| | |
|---|---|
| Backend | [stories](../../../../backend/internal/stories/README.md) |
| Feature flags named here | `full_story`, `story_rewards` |
| Used by | [articles](../articles/README.md), [profile](../profile/README.md), [engagement](../engagement/README.md), `lib/shared`, `lib/app` |
| Tests | `app/test/features/stories/` |

## Key files

| Path | Role |
|---|---|
| `data` | `StoriesRepository`, the only caller of `StoryService` |
| `domain` | Labels, reasons, flags |
| `presentation/full_story_screen.dart` | `/full-story`: the notes to rate and the viewer's own |
| `presentation/bloc` | `FullStoryCubit`: one story; `NotesToRateCubit`: the notes to rate |
| `presentation/widgets` | The context under a post (`post_context.dart`), the sheets, badges, and the checks that hide all of it while the flag is off |

<details><summary>RPCs it calls</summary>

- **StoryService**: addStoryNode, getContributorStats, getStory, listMyStoryNodes, listNotesToRate, recordStoryRead, reportStoryNode, voteStoryNode

</details>

## How to extend

- **A new action on a note:** `FullStoryCubit`, then `story_note_row.dart` (its menu) or `story_rating_row.dart`.
- **A new reason:** `story_reason.dart`: its label, its question and where the server files it.

## Watch out

- Other features show its widgets: a post shows its context through `PostContext`. Wrap links with `story_guards.dart`.
- Every call names the post through which the story was opened.

## See also

- [FULL_STORY.md](../../../../docs/design/FULL_STORY.md)
