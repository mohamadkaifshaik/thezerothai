# stories

Full Story: context that people add to a post (what came before, what came after), with sources, votes and recognition for those who add it. Off in every environment.

| | |
|---|---|
| Service | `dzeroth.stories.v1.StoryService`, specified in [stories.proto](../../../proto/dzeroth/stories/v1/stories.proto) |
| Owns (Firestore) | `stories`, `storyNodes`, `storyNodeVotes`, `storyVoters`, `storyVoteClaims`, `storyRewardEvents`, `storyContributors`, `storyReadCounts` |
| Feature flags named here | `full_story`, `story_rewards` |
| In the app | [stories](../../../app/lib/features/stories/README.md) |
| Used by | [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go`, `validate.go` | Interfaces and input rules |
| `server.go`, `server_rewards.go`, `server_rate.go` | Handlers; the last lists the notes to rate |
| `rules.go`, `decide.go`, `review.go`, `trust.go` | How a note is published, hidden or frozen, and how votes are weighed |
| `settler.go` | Settles held and frozen notes by the clock, on the cron tick |
| `lead.go` | The note a feed shows under a post |
| `answers.go` | A note that is a post: its check before the post, its note after it, its deletion |
| `outcomes.go` | What follows a published or dismissed note: notifications, and the post's quotes and reposts |
| `source.go`, `rdap.go` | Checks on a source link, and the age of its domain |
| `scam.go` | Warning about posts that share a known scam link |
| `rewards.go`, `reads.go` | Points, tiers and "people helped" |
| `repo.go`, `repo_rewards.go`, `summaries.go`, `lifecycle.go`, `operator.go` | Storage, summaries for feeds, erasure, `opsctl story` |

<details><summary>RPCs</summary>

- **StoryService**: GetStory, AddStoryNode, VoteStoryNode, ReportStoryNode, GetContributorStats, ListMyStoryNodes, RecordStoryRead, ListNotesToRate

</details>

## Dependencies

- [posts](../posts/README.md): the post a story belongs to, and who may see it

## How to extend

- **A new rule for publishing a note:** `rules.go` and `decide.go`. Decisions are made in one transaction per vote or report.

## Watch out

- A story is reached only through a post that the caller can see.
- Feeds never read the notes, only the summary. It holds a copy of the lead note: a transaction that moves a note calls `keepLead`.
- Nobody is on duty: a state that waits for an operator would wait forever. Ratings or the Settler must end it.
- An answer's words are the post's. Never put them on the wire to anyone but its author: the post decides who may read it.
- Points are a ledger. Correct a mistake with a new entry, never by changing an old one.

## See also

- [FULL_STORY.md](../../../docs/design/FULL_STORY.md)
