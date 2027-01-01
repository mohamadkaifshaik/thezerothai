# Full Story readiness

Full Story lets people add context to a post, with a source link when they have one: what happened before it and what happened after. Context notes
("nodes") join a story; the community rates each note, and the note most people find helpful stands under the post.
Nobody is on duty to approve notes: ratings publish them, take them down and settle every dispute. A story is DEVELOPING,
VERIFIED (a published AFTER note), DISPUTED (a published note was frozen by reports and is being rated again) or a
SCAM_WARNING that an operator set. The feature is behind `FEATURE_FULL_STORY` (wire name `full_story`), off by default
everywhere. This record says what shipped, the rules the backend enforces, the levers an operator has, and what still
holds the verdict.

## What shipped

PR #1233 (`feat/full-story`), merged to main on 2026-12-11 (commit f6f2769a) and still off in every environment.
The production-readiness audit of 2026-12-19 hardened it in four phases (A to D). The discovery, quick form and rewards
upgrade of 2026-12-28 moved the entry point into the post's action row, made the source link and the title optional and
added contributor recognition behind its own flag, `FEATURE_STORY_REWARDS` (wire name `story_rewards`, off everywhere).
On 2027-01-01 the app replaced the timeline with one list and the three rating buttons with one row ("The notes"), and
because no operator works the queue, the rules changed so that ratings alone settle everything, context moved under the
post ("Under the post") and the Full Story page, the notes-to-rate list and three notifications were added. The same day
a post of one's own became a second kind of context ("Answering with a post"). The rules below are as of then.

- `proto/dzeroth/stories/v1/stories.proto`: `StoryService` (GetStory, AddStoryNode, VoteStoryNode, ReportStoryNode,
  ListNotesToRate, and behind `story_rewards` GetContributorStats, ListMyStoryNodes, RecordStoryRead).
  `CreatePostRequest.full_story_reason` publishes a quote as the full story of the post it quotes.
  Every call on a story names the post it is reached through (`post_id`, required). `Post.story` and `EmbeddedPost.story` carry
  a `StorySummary` (id, title, status, published and pending note counts, the lead note) on every post producer.
- `backend/internal/stories`: Firestore layout `stories/{id}`, `storyNodes/{id}`, `storyNodeVotes/{nodeId}_{uid}`,
  `storyVoters/{uid}`, `storyVoteClaims/{d_|s_}{hash}`, and for recognition `storyRewardEvents/{nodeId}_{seq}`,
  `storyContributors/{uid}`, `storyReadCounts/{window}_{storyId}_{shard}`; the state machine (`rules.go`, `decide.go`), the Firestore
  repository, the source checks, the operator levers and the account eraser and export sections.
- `backend/cmd/opsctl`: `opsctl story` (below).
- `app/`: the context under a post, the book in the action row, the sheet of notes, the quick form and votes, and the
  Full Story page, behind `enabled_features` `full_story`; the badge, the impact card, the list of own notes and the milestone row, behind `story_rewards` too.

## Under the post

- **The lead note** (`PostContext`, `StoryLeadCard`): above the actions, "Readers added context", the reason, the note's
  words (4 lines in a list, all of them on the opened post), the source's domain and "See full story". It is the
  published note with the most helpful votes. It never says who wrote it. Disputed stories say so.
- **Before anything is published, one line**: "A reader added context. Rate it", only for accounts whose ratings count
  (7 days old). It never shows a word of the note: nobody puts words under a post alone.
- A repost row shows its original's; a quote and a link card carry the lead note of the post they show, without the
  line that asks for ratings. A scam warning shows its red pill instead.
- **Feeds never read notes.** The story document keeps a copy of its lead note (`storyDoc.Lead`, `lead.go`). Every
  transaction that moves a note keeps it right: a vote, a report, the Settler, an operator and an erasure. When the lead
  leaves, the next best is read in the same transaction.

## Answering with a post

"Post the full story" answers a post with a post of one's own: a quote, with up to 20 photos or a video, under its author's
name. It is an ordinary quote everywhere (profile, feeds, replies), and it is a note of the original's story too.

- **Writing it** is the quote composer (`/compose?quote=<id>&story=<reason>`) with the six reasons on top and the reason's
  question in the field. Post needs a reason and 15 characters. "Just quote" drops the reason and keeps the words.
- **The ways there**: the quick form, which passes on the reason already picked, and the Full Story sheet, beside "Write a
  note". Neither offers it where the server would refuse the quote: `quotes` off, a members-only post, somebody else's
  protected post, a protected viewer. Those still take a note.
- **The rules are those of a note**: the identity and 7-day gate, the daily limit, the story's room, the ratings that publish it
  and take it down. An account adds one answer per post; its notes have their own places beside it. A protected account
  can't answer (`answer_protected`), since few readers could see the post. Its words can't be edited either, as no post's can.
- **All or nothing.** CreatePost checks every rule first (`PrepareAnswer`, a dry run of AddStoryNode) and posts nothing when one
  fails: the author chooses between fixing it and a plain quote. The post and the work that adds its note commit together
  (outbox kind `story_answer`); the note is added right after, or by the sweep. Only a story that closed in
  between (a scam warning, the last place taken) leaves the post a plain quote.
- **Its source** is the first link in the post that leads outside dzeroth, checked like a note's. A link that fails the check is
  not an error: the answer then counts as one without a link and needs more ratings.
- **Readers see the post itself, never a copy of its words.** The wire names it (`answer_post_id`, with an empty `summary`) and the
  app reads it as the reader: a block, a protected account or a removal hides it. Under the original stand its first photo
  (or the still of its video, unless that is marked as sensitive), its author and its words; the sheet and the page of notes to rate show it whole, and a tap opens it. Where it can't be
  read, the lead note says only "Readers added context" and the page of notes to rate leaves it out.
- **On the answer itself** the context of the quoted post would be the answer again, so it says "Readers found this full story
  helpful" instead.
- **Deleting the post**, or a moderator taking it down (the console and `opsctl takedown-post`), takes its note out of the story
  with its ratings and points (`AnswerDeleted`). A deletion is retried until that is done; a takedown that could not finish it
  says so, and running `opsctl takedown-post` again does. It does not count against the author, who may answer again, and
  `restore-post` brings the post back as a plain quote.
- It is rated knowing who wrote it, unlike a note. That is the price of a post: its author is part of it.

## The Full Story page

`/full-story`, from the drawer and the rail's More menu: the notes that wait for ratings, each under its post
(`ListNotesToRate`), and with `story_rewards` the viewer's own. The list leaves out the viewer's own notes, the ones they
rated or reported, scam warnings, and posts they may not see. This is where a note on a post few people open gets its
ratings.

## The book and the quick form

- **One book, before Save**, on every post that takes context. It only adds: what there is to read or rate stands right
  above it. A scam warning has none.
- A row too narrow for all its actions gives up the views stat, so it stays on one line.
- Replies have no book; there, and on a card without an action row, "Add Full Story" is in the menu. A repost row adds
  to its original's story.
- **The form** (`QuickFullStorySheet`) offers "Post the full story" first. A note needs a quick reason and 15 characters. No reason is preset: it labels the note for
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

## What people are told (`full_story`)

- The author of a note or an answer, once when it is published and once when it is dismissed. The post's author, once per post, when
  context first stands under it (not about their own note). Raters decided it together, so none of the three names
  anyone. Each opens the post.
- The follow-up (`outcomes.go`) is staged in the outbox by the transaction that moved the note, tried right after it, and
  left to the sweep otherwise. It also puts the story on reposts and quotes made before the note (at most 500 of each).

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
- **Earned votes.** A vote counts only from an account older than 7 days with a verified contact, and only when it does
  not serve the voter's own side. A helpful vote does not count from a follower of the note's author, nor from the network
  the note was added from. A vote against it does not count from the post's author or one of their followers, and a report
  does not count from those followers. The other way round both count: someone who follows the post's author and still
  finds the context helpful speaks against their own side, and a popular account would otherwise have nobody left to rate
  the context on its posts. Other votes are recorded with weight 0 (the caller still sees their own vote).
- **Pending notes are for raters.** A note still being rated is shown only to accounts that could rate it (the same
  identity and 7-day rule), to its author and to anyone who already voted on or reported it. Everyone else sees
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
  2 minutes on a pending note, or a promotion whose whole quorum (3, or 5 without a link) arrived within 2 minutes, hold it
  as FLAGGED_FOR_REVIEW. Votes still count, and an hour after the last one the usual rules settle it. Flipping a vote back
  and forth does not count twice.
- **Promotion.** A pending note with a source link is published at 3 counted helpful votes and a helpful share of at least
  3/4, once those votes come from at least 2 networks (`PromoteMinNetworks`). One without a link needs 5 votes, 4/5 and 3
  networks (`Unlinked*`): only its raters vouch for it. One that reports would already freeze waits until its helpful
  votes outweigh them.
- **Withdrawal.** A published note goes back to pending at 3 counted unhelpful votes, when there are at least as many of
  them as helpful ones. It can be published again.
- **Dismissal.** A pending note is dismissed at 3 counted votes against it (NO_CONTEXT_NEEDED or UNHELPFUL) and a share of
  at least 2/3, so a handful of votes cannot bury a note that most people found helpful. So is one with at least 3 counted
  reports from 2 networks and more reports than helpful votes.
- **Reports freeze.** Counted reports take a published note down (frozen) and mark the story DISPUTED once there are at
  least 3, at least one per 4 helpful votes, from at least 2 networks. It is published again once more than 4 helpful votes
  stand against each report, dismissed by the rule above, or rejected after 7 days without a vote.
- **The Settler** (`settler.go`) rides the existing cron ticks with the fold of opens and settles what no vote will: held
  notes after an hour and frozen ones after a week. No state waits for a person.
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

None of these is needed for notes to work; they are there for the day someone has to step in. Only an operator can set a scam
warning or approve a title.

Every command runs as a staff member (`--actor UID` or `OPSCTL_ACTOR`) whose role allows it: queue and counts need
read-reports, mute-voter enforce-account, every other write enforce-content. Every write appends an ENFORCEMENT entry
to the moderation audit log (`opsctl audit list --target STORY:ID`, `STORY_NODE:ID`, `POST:ID` or `ACCOUNT:UID`), asks
for confirmation on prod and prints an audit line (`audit: story <sub> project=.. at=..`); account ids print only as
`uid_hash`.

| Command | Does |
|---|---|
| `queue` | Notes an operator may want to look at: flagged first, then frozen, then reported. |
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
- `internal/stories/outcomes_integration_test.go`: who is told what and once, a failed follow-up left in the outbox, a
  quote that gets the story, the lead note and its successor after a withdrawal and an erasure, the Settler's clock, and
  the pages of notes in review.
- `internal/stories/answers_integration_test.go`, `internal/posts/story_answer_test.go` and
  `internal/apiserver/story_answer_chain_integration_test.go`: a post that answers, over the real API too: its rules, a
  replay, a join that failed and is retried, its source, who may see it, and its deletion.
- `internal/stories/rewards_integration_test.go`: the award, freeze, republish and reject cycle with the ledger checked
  against the totals at every step, votes arriving together on the boundary, the fold of opens run twice, a milestone
  whose notification failed, paging, the guardrail, erasure and export.
- `backend/e2e/client_rules_test.go` seeds every story collection and checks that no client can read, write or query
  them.
- Explore's misleading filter, including its fail-closed path: `internal/search/explore_misleading_test.go`.
- App: `test/features/stories/` (labels, tones, loading, offline retry, a 320 dp screen, the quick form, the Full Story
  page, recognition; `story_answer_test.dart` for answering with a post), `test/shared/widgets/post/card/post_card_full_story_test.dart` (the context under a post, its
  quotes and reposts, the line that asks for ratings), `test/looks/full_story_look_test.dart` and `story_answer_look_test.dart` (pictures on phone, tablet and desktop, large text,
  contrast, spoken labels, keyboard focus) and `test/features/articles/data/rpc_articles_repository_test.dart` (an Article's scam story).
- Load: `loadtest/scenarios/full_story.js` (k6 against the emulators; not run in CI).
- `TestStoryVoteClaimsTTLFieldIsInTerraform` keeps the Terraform TTL entry and the code in step.

## Known limits

- A repost or quote copies its original's story id when it is made. Copies made before the first note was published get
  it with that publication, at most 500 reposts and 500 quotes per post. A copy made while a note still waited has the id
  already.
- A note published before the lead note existed shows "Readers added context" without its words until the next vote on
  one of its story's notes.
- An answer under a post is read when its card is first drawn: one GetPost, kept five minutes, like a link card's.
- While the author of an answer is suspended or has made their account protected, the original still says "Readers added
  context", with the way to the full story and without the post.
- An answer's author is known while it is rated, so people can rate the person. The rules on who counts (followers, networks,
  one's own side) are what stands against that.
- A feed answers from a summary cached for 30 seconds per instance, so a note that was just published or withdrawn can take
  that long to follow. The reader who rated it sees it at once.
- Explore reads story summaries twice per page (the misleading filter, then the hydration); both are batched, and
  answers are cached in each instance for 30 seconds (5000 entries), so an operator's scam or misleading mark can take
  up to 30 seconds to reach every reader. If the misleading check fails, Explore drops every post on that page that
  carries a story (fail closed) rather than show a misleading one.
- A late vote that lands while a note is being deleted is deleted in the same transaction.
- `storyNodes` keeps no single-field index on `summary`, `sourceUrl`, `recentHelpfulAt`, `reportNetworks` or
  `helpfulNetworks` (no query reads them); a query on one of them needs the exemption removed first.
- Report evidence for a note is not yet a moderation report target.
- **The bar is low because the community is small.** Three people who agree, on two networks, can put a note under a post,
  and three others can take it down. Raise `PromoteMinHelpful`, `PromoteMinNetworks` and the `Unlinked*` ones in `api.go` as
  more people rate; they are constants, so that is one deploy.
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
- The flag ceiling (`scripts/promotion/flag-ceiling.json`, `FULL_STORY` may be `on` in dev and is `off` in prod). The Terraform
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
- When to raise the bar for publishing (`api.go`) as more people rate, and whether to add a 24-hour velocity window on top
  of the 2-minute one.
- A separate flag for the scam-link warning, so it can run while community notes stay off.
