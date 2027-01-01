# Full Story readiness

Full Story lets people add context to a post, with a source link when they have one: what happened before it and what happened after. Context notes
("nodes") join a story; the community rates each note, and a note that enough independent, established accounts rate
helpful is published with the story. A story is DEVELOPING, VERIFIED (a published AFTER note), DISPUTED (a
published note was frozen by reports and waits for an operator) or a SCAM_WARNING that an operator set. The feature is
behind `FEATURE_FULL_STORY` (wire name `full_story`), off by default everywhere. This record says what shipped, the
rules the backend enforces, how an operator works the queue, and what still holds the verdict.

## What shipped

PR #1233 (`feat/full-story`), merged to main on 2026-12-11 (commit f6f2769a) and still off in every environment.
The production-readiness audit of 2026-12-19 hardened it in four phases (A to D). The discovery, quick form and rewards
upgrade of 2026-12-28 moved the entry point into the post's action row, made the source link and the title optional and
added contributor recognition behind its own flag, `FEATURE_STORY_REWARDS` (wire name `story_rewards`, off everywhere).
On 2027-01-01 the app replaced the timeline with one list and the three rating buttons with one row ("The notes"); the
server's rules did not change. The rules below are as of then.

- `proto/dzeroth/stories/v1/stories.proto`: `StoryService` (GetStory, AddStoryNode, VoteStoryNode, ReportStoryNode,
  and behind `story_rewards` GetContributorStats, ListMyStoryNodes, RecordStoryRead).
  Every call on a story names the post it is reached through (`post_id`, required). `Post.story` and `EmbeddedPost.story` carry
  a `StorySummary` (id, title, status, published and pending note counts) on every post producer.
- `backend/internal/stories`: Firestore layout `stories/{id}`, `storyNodes/{id}`, `storyNodeVotes/{nodeId}_{uid}`,
  `storyVoters/{uid}`, `storyVoteClaims/{d_|s_}{hash}`, and for recognition `storyRewardEvents/{nodeId}_{seq}`,
  `storyContributors/{uid}`, `storyReadCounts/{window}_{storyId}_{shard}`; the state machine (`rules.go`, `decide.go`), the Firestore
  repository, the source checks, the operator levers and the account eraser and export sections.
- `backend/cmd/opsctl`: `opsctl story` (below).
- `app/`: the button in the action row, the sheet of notes, the quick form and votes, behind `enabled_features`
  `full_story`; the badge, the impact card, the list of own notes and the milestone row, behind `story_rewards` too.

## The button and the quick form

- **One button, before Save** (`FullStoryActionButton`). No story: a quiet book that opens the form. Notes in review: the
  same with a teal dot, only for accounts old enough to rate (30 days; younger ones are not shown notes in review), and
  it opens the notes to rate. Something published: a filled pill that opens the notes, teal, or violet while disputed. A
  scam warning has no button: its red pill stays under the text.
- The row measures itself: "Full Story", then "Story", then the glyph, then no views stat, so it stays on one line. The
  tooltip and the spoken label never change.
- Replies show the button only where there is context; elsewhere, and on a card without an action row, "Add Full Story"
  is in the menu. A repost row adds to and reads its original's story.
- **The form** (`QuickFullStorySheet`) needs a quick reason and 15 characters. No reason is preset: it labels the note for
  every reader. Each asks its own question, since "What is missing?" got comments. It also settles the story type and the
  side the server files the note under, which nobody is asked about or shown:

| Reason | Asks | Type | Side |
|---|---|---|---|
| Missing context | What should readers know? | event | after |
| Old clip | When and where is it really from? | event | before |
| Misleading | What is wrong, and what is true? | claim | before |
| Edited / AI | What was changed? | claim | before |
| Scam / Fake | How does the scam work? | claim | after |
| Later update | What happened next? | event | after |

- The app sends no title: a story is named after the reason. Like any title it stays hidden until an operator approves it.
- **Only a later update is an outcome.** A published AFTER note makes the story VERIFIED ("Outcome added") only when its
  reason is Later update or unset (`givesOutcome`). One account may add one outcome and one other note on that side.
- **Notes are anonymous unless their author says otherwise.** "Show my name on this note" is off by default. The name is
  sent only on a PUBLISHED note, so nobody rates a person, and only to a viewer who may see the author (active, no block
  or mute). A failed lookup leaves the note anonymous.

## The notes

- **One list, no timeline** (`FullStorySheet`). Published notes come first, the most helpful on top, then the ones waiting
  for ratings. Before and After said little to readers, and a tab hid the notes that needed ratings. The order is set when
  the notes load: a rating never moves a row under the reader's finger.
- **A note is laid out like a post** (`StoryNoteRow`): who and when, its reason as a label, its words, its source. Report is
  in its menu. The label is amber, or teal for a later update, never the red of a scam warning.
- **Rating is one slim row** (`StoryRatingRow`): Helpful, Not helpful and, while the note is in review, Not needed (spoken as
  "No context needed"). A published note can be rated Helpful or Not helpful too; the server always took those votes. The
  words stay beside the glyphs. Where they don't fit, a narrow screen shows glyphs and counts, and large text takes a
  second line.

## Contributor recognition (`story_rewards`)

- **Points exist while a note is published.** 0 for submitting, 10 once it is published, 15 with a source link. A freeze,
  an operator's rejection or a rejection for a scam link takes them back; publishing it again awards them again. There is
  no early bonus: stories have no signal for a fast-rising post, and it would reward speed.
- **One ledger record per change**, written in the transaction that moved the note. The note keeps what it was settled as
  (`outcome`, `rewardPoints`, `rewardSeq`), so a retry or a second run changes nothing, and the ledger always adds up to
  the totals. It is kept whether or not the flag is on: the flag decides who sees it.
- **Accuracy** is published / (published + rejected). Notes in review and frozen ones are undecided. A note rejected
  because its link was flagged as a scam *later* loses its points but does not count against its author.
- **Tiers:** Contributor 3 at 70 %, Context Builder 15 at 80 %, Trusted Contributor 50 at 88 %. A tier follows the
  numbers down as well as up. No tier is called verified or wears a check mark.
- **Guardrail:** fewer than 6 helpful among the last 10 rated notes hold the tier where it is and allow 5 notes a day
  (`daily_limit`) instead of 20.
- **What others see** counts only notes the author put their name on, so a public number never gives away who wrote an
  anonymous one.
- **People helped** is about how many people opened a story that shows one of the account's published notes. The
  authors of a story's notes do not count, a repeat within a day usually does not, and nothing about who read what is
  stored, so it is an estimate. Counts are folded into the totals on the existing cron ticks (`/internal/cron/story-reads`
  runs it alone).
- **Milestones** at 10, 50, 250, 1,000 and 10,000 people send one notification each, ever, through the outbox. It names
  nobody. Nothing else about recognition notifies.

## Who can see, add, link and vote

- **Reads go through a visible post.** GetStory, a vote and a report each name a post; the server loads it as the
  caller (`posts.GetForViewer`, so blocks, private accounts and removals apply) and refuses unless that post belongs to
  the story. A story is never reachable by id alone. Any failure answers `NOT_FOUND`, so the answer never says that a
  hidden story exists.
- **Adding context needs a verified identity** (verified email or phone; anonymous accounts never, except on the auth
  emulator) and an account at least 7 days old (an identity-verified badge lifts the age rule; a paid checkmark does
  not).
- **Titles are reviewed.** Whoever starts a story names it, but the title never reaches readers until an operator
  approves it (`opsctl story title`) or marks the story a scam: until then the pill and sheet say "Full Story · N notes".
- **What readers are told.** The wire's VERIFIED means a published AFTER note says how it ended. It is community-rated,
  so the app labels it "Full Story · Outcome added" with a timeline icon, never "Verified" or a check mark (which would
  read as the account badge). A disputed story is violet everywhere, so it never reads
  as one still developing; notes still being rated stand under "Waiting for ratings". The pill's tap
  target is 48 dp (its drawn height stays 36 dp).
- **Scam warnings are the operators' word.** A SCAM_WARNING story takes no new notes (`FAILED_PRECONDITION`
  `story_locked`), votes never publish a note inside one, and the app's link warning shows only the warning's approved
  title, never a community note.
- **Linking is the author's.** Anyone may start a new story on a post that has none. Only the post's author can link
  their post into an existing story (`FAILED_PRECONDITION` `link_not_allowed`), and no post is ever linked into a
  SCAM_WARNING. Reposts are refused (`post_kind`); context goes on the original.
- **Earned votes.** A vote counts only from an account older than 30 days with a verified contact, that does not
  follow the note's author or the post's author. Other votes are recorded with weight 0 (the caller still sees their
  own vote).
- **Pending notes are for raters.** A note still being rated is shown only to accounts that could rate it (the same
  identity and 30-day rule), to its author and to anyone who already voted on or reported it. Everyone else sees
  published notes only, so a pending note is not a way to put unreviewed text in front of every reader.
- **Daily caps.** Per account and day: 20 notes added (`STORY_NODES_ADDED_PER_DAY`), 300 votes
  (`STORY_VOTES_PER_DAY`) and 50 reports (`STORY_REPORTS_PER_DAY`), counted with the other daily caps.
- **Dismissed notes free their slot.** A story holds 50 live notes; a rejected or dismissed one no longer takes a slot,
  but a story never takes more than 100 notes in all (`MaxNodesEver`), so dismissing does not open an endless queue.
- **One device, one network.** A note counts one account per device token (a vote or report without a token is recorded
  but never counted) and at most 3 accounts per network
  (`MaxCountedPerSubnet`, a /24 or /48). Device and network are stored only as keyed hashes salted with the note id,
  never raw; the claims expire after 90 days (`ClaimTTL`, Terraform `story_vote_claims_expire_at`).
- **Velocity breaker.** Only counted helpful votes enter the window (throwaway accounts can't trip it). 15 of them within
  2 minutes on a pending note, or a promotion whose whole quorum (5, or 10 without a link) arrived within 2 minutes, hold it as
  FLAGGED_FOR_REVIEW for an operator. Flipping a vote back and forth does not count twice.
- **Promotion and dismissal.** A pending note with a source link is published at 5 counted helpful votes and a helpful
  share of at least 3/4, once those votes come from at least 3 networks (`PromoteMinNetworks`; a quorum from one or two
  networks waits). One without a link needs 10 votes, 4/5 and 4 networks (`Unlinked*`): only its raters vouch for it.
  A pending note that reports would already freeze is held as FLAGGED_FOR_REVIEW instead of published. It is dismissed at 3 counted votes against it (NO_CONTEXT_NEEDED or UNHELPFUL) and a share of at least 2/3, so a
  handful of votes cannot bury a note that most people found helpful.
- **Reports freeze.** Counted reports take a published note down (frozen) and mark the story DISPUTED once
  there are at least 3, at least one per 4 helpful votes, from at least 2 networks. Only an operator settles a frozen
  note: votes never promote or dismiss it.
- **Scam links in posts.** Every link of a new post is checked against the scam-link list (shortened links are
  followed first, at most 3 in 2.5 s), and the post stores its normalized link keys so `opsctl story scam` also links
  posts made before the flag. Keys drop tracking parameters but keep the query that names a page (one video, not all
  of `/watch`). A quote of a scam post shows the red pill on the embed and the link warning on its links. An Article's
  body links are checked the same way when it is published and on every edit (`scam_link`), and the reader shows the
  scam link warning before opening a link from an Article whose post is a scam warning.
- **Notes are not edited.** A note can't be changed once added, so its votes always rate the text people saw. A
  scheduled post is checked against the scam-link list when it is scheduled and again on every edit, so it can't be
  scheduled clean and edited to carry a flagged link.

## Source checks

A note may have no source link: the sheet then says "No link attached" and it needs more ratings. A link that is given
is checked in full. It must be `http` or `https`. Link shorteners are refused. The link is followed by the server with at most
3 redirects in 3 seconds, and every hop is refused if it resolves to a private, loopback, link-local, metadata, NAT64,
Teredo or IPv4-compatible address (SSRF guard). A link that can't be opened is refused (`source_unreachable`), and so
is one on the platform's scam-link list (`scam_source`; a list read error refuses rather than lets it through).
Hosts are stored as punycode; a mixed-script look-alike, and a whole-script one whose letters all read as Latin (an
all-Cyrillic "ехро.com"), is shown as punycode. The app flags any non-Latin or punycode source address on its chip and
asks before opening it, published or not. Where the server sent no domain, the app's root-domain guess keeps the subdomain on shared hosts
(`x.github.io`, `x.vercel.app` and the like), so a page there is never shown as the platform's. A source whose domain was registered less
than 90 days ago is refused (`source_too_new`); that age lookup (RDAP, single-flighted, a failed bootstrap remembered for
a minute) fails open, so an unknown date lets the link through, and the TLD is logged. The Safe Browsing check is a stub: no API key, no service.

## Operator levers (`opsctl story`)

Every command runs as a staff member (`--actor UID` or `OPSCTL_ACTOR`) whose role allows it: queue and counts need
read-reports, mute-voter enforce-account, every other write enforce-content. Every write appends an ENFORCEMENT entry
to the moderation audit log (`opsctl audit list --target STORY:ID`, `STORY_NODE:ID`, `POST:ID` or `ACCOUNT:UID`), asks
for confirmation on prod and prints an audit line (`audit: story <sub> project=.. at=..`); account ids print only as
`uid_hash`.

| Command | Does |
|---|---|
| `queue` | Notes waiting for an operator: flagged first, then frozen, then reported. |
| `counts` | Aggregate counts only (no ids, titles or accounts). |
| `review NODE publish\|reject\|pending` | Settles a note. A rejection counts against every account whose counted vote on it is helpful (each vote once, so a rejection that stopped half way is finished by running it again); 3 such counts mute the account's votes. |
| `scam STORY --link URL [--link ...] [--title T]` | Marks a story SCAM_WARNING, adds its links to the scam-link list and links existing posts that carry them. A post in another (non-scam) story is moved into the warning (`storyIdBeforeScam` keeps the old id), and the reposts and quotes of every linked post get the warning on their embed. |
| | After marking, notes in any story whose source cites one of the flagged links are rejected (their raters are not counted against). Notes added before `sourceKeys` was stored are not found. |
| `clear-scam STORY` | Lifts a scam warning. |
| `misleading STORY on\|off` | Drops the story's posts (and quotes and reposts of them) from Explore. |
| `title STORY [--title T]` | Approves a story's title, replacing it first with `--title`. |
| `unlink POST` | Takes a post out of its story. |
| `mute-voter --user UID on\|off` | Mutes or restores one account's votes. |

## Privacy and erasure

The account eraser withdraws the account's votes and reports from the counts, deletes its notes (unfreezing a frozen
one first), deletes its device and network claims, its voter standing, its context-point ledger and its totals, and clears its id from the stories it
created and from notes added to its posts. The export section lists the stories the account started, its notes, its votes, its context points and its totals. No raw IP address
or device token is stored anywhere.

## Verification

- Unit tests: `go test ./internal/stories/ ./internal/posts/ ./internal/search/ ./internal/apiserver/ ./cmd/opsctl/`
  (rules, decisions, access, anti-brigading, loopholes, the opsctl command).
- Firestore emulator tests (`make test-int`, CI): `internal/stories/repo_integration_test.go` covers add and link,
  replay, promotion, the network cap and its claim TTL, a freeze and the DISPUTED status, an operator rejection run
  twice, the queue, counts, unlink, title, the link rule and claim erasure, the scam backfill and source rejection, a
  scam mark racing new notes, and a vote racing its voter's erasure.
- `internal/stories/rewards_integration_test.go`: the award, freeze, republish and reject cycle with the ledger checked
  against the totals at every step, votes arriving together on the boundary, the fold of opens run twice, a milestone
  whose notification failed, paging, the guardrail, erasure and export.
- `backend/e2e/client_rules_test.go` seeds every story collection and checks that no client can read, write or query
  them.
- Explore's misleading filter, including its fail-closed path: `internal/search/explore_misleading_test.go`.
- App: `test/features/stories/` (labels, tones, the button's states and fit, loading, offline retry, a 320 dp screen, the
  quick form, recognition), `test/looks/full_story_look_test.dart` (pictures on phone, tablet and desktop, large text,
  contrast, spoken labels, keyboard focus) and `test/features/articles/data/rpc_articles_repository_test.dart` (an Article's scam story).
- Load: `loadtest/scenarios/full_story.js` (k6 against the emulators; not run in CI).
- `TestStoryVoteClaimsTTLFieldIsInTerraform` keeps the Terraform TTL entry and the code in step.

## Known limits

- A repost or quote copies its original's story id when it is made. Context linked to the original later does not
  show on copies made earlier, except a scam warning: `opsctl story scam` marks the copies' embeds (at most 500 reposts
  and 500 quotes per post).
- Explore reads story summaries twice per page (the misleading filter, then the hydration); both are batched, and
  answers are cached in each instance for 30 seconds (5000 entries), so an operator's scam or misleading mark can take
  up to 30 seconds to reach every reader. If the misleading check fails, Explore drops every post on that page that
  carries a story (fail closed) rather than show a misleading one.
- A late vote that lands while a note is being deleted is deleted in the same transaction.
- `storyNodes` keeps no single-field index on `summary`, `sourceUrl`, `recentHelpfulAt`, `reportNetworks` or
  `helpfulNetworks` (no query reads them); a query on one of them needs the exemption removed first.
- Report evidence for a note is not yet a moderation report target (`opsctl story queue` is the queue).
- Only an operator can take a post out of a story (`opsctl story unlink`): a post's author can't detach a story someone
  else started on it, and a deleted post's story and notes stay until erasure or an operator removes them.
- GetStory reads the story, up to 100 notes and the caller's votes in one call (no paging), and every vote transaction
  reads the story document: a very hot story is bound by Firestore's write rate on one document.
- The device token is any string the client sends (only its presence and length are checked), so one device can
  present many tokens; the network cap (3 accounts per /24 or /48) is the stronger of the two limits.
- A source's domain age fails open (an RDAP error or a TLD without RDAP lets the link through), and a source is
  checked when the note is added only; `opsctl story scam` rejects notes citing a newly flagged link, but a domain
  that changes hands later is not re-checked.
- The source check sends a HEAD request from the API to the cited site, which shows the site our egress address and
  refuses a real but slow site after 3 seconds (`source_unreachable`). The RDAP cache holds 10,000 domains and, when
  full, drops expired entries first and then single entries (never the whole cache).
- An AddStoryNode replay (same idempotency key, same caller) is answered before the account gate and the visibility
  check; it only ever returns what that caller already added.
- Scam-link matching covers `http(s)://` and `www.` links in posts and Articles. Direct messages and bare domains
  (`example.com` with no scheme) are not matched.

- Someone who just added context still sees the plain book on that post until the feed refreshes.
- People helped can be raised by many accounts opening one story: each counts once a day per instance. It moves no points
  and no tier, only the milestones.

## Open decisions (owner)

- Deploying the composite index `storyNodes (authorId, createdAt desc)` before `story_rewards` turns on: "View stories"
  fails without it.
- The `FEATURE_STORY_REWARDS` ceiling (`off` in prod) and the Terraform `feature_story_rewards*` variables (default `off`).
- Whether the privacy page should name context points and people helped before `story_rewards` turns on for real users.
- The flag ceiling (`scripts/promotion/flag-ceiling.json`, `FULL_STORY` is `off` in every environment). The Terraform
  `feature_full_story*` variables exist and default to `off`; `terraform_data.full_story_ttl_guard` refuses a plan above
  `off` while the `storyVoteClaims` TTL policy is missing.
- Whether the per-install device token may be kept across sign-out (privacy review).
- A dedicated secret for the vote-dedup hashes instead of reusing `CursorHMACKey`.
- A `STORY_NODE` report target in moderation.
- Load tests and monitoring alerts before any percent rollout. Log-based metrics for the fail-open paths
  (`story_summaries_failed`, `scam_link_check_failed`, `explore_misleading_check_failed`, `source_age_lookup_failed`)
  need the founder's cost approval like every other monitoring resource.
- Applying the `story_vote_claims_expire_at` TTL (edited only, not applied).
- Whether scam-link warnings should cover direct messages and bare domains.
- Whether to require more than 5 counted votes to publish, or a 24-hour velocity window on top of the 2-minute one
  (both change how fast honest notes publish; the network-diversity rule already applies).
- A separate flag for the scam-link warning, so it can run while community notes stay off.
