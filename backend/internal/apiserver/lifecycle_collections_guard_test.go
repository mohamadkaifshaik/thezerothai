package apiserver

// The collection-coverage guard. Every Firestore collection and GCS
// prefix the data model (and each later slice) names must map to a registered deletion step (Eraser), a registered
// export section, or a cited residue allowlist entry. The scan reads the Go sources of
// backend/internal/* and backend/pkg/platform/* and fails, naming the constant, when a module names a collection that
// has no row. The same table and allowlist drive the emulator residue sweep (account_lifecycle_sweep_integration_test.go).
// No emulator is needed, so this runs in `make ci`.

import (
	"context"
	"go/ast"
	"go/parser"
	"go/token"
	"io/fs"
	"path/filepath"
	"regexp"
	"slices"
	"sort"
	"strconv"
	"strings"
	"testing"
	"time"

	apilifecycle "github.com/dzeroth/dzeroth/backend/internal/apiserver/lifecycle"
	"github.com/dzeroth/dzeroth/backend/internal/billing"

	"github.com/dzeroth/dzeroth/backend/internal/beacons"
	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/engagement"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/internal/lists"
	"github.com/dzeroth/dzeroth/backend/internal/location"
	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/rankings"
	"github.com/dzeroth/dzeroth/backend/internal/search"
	"github.com/dzeroth/dzeroth/backend/internal/stories"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
)

// disposition says what happens to a collection when its owner's account is deleted.
type disposition int

const (
	// erasedByStep: a registered deletion step (collectionRow.Step) removes the user's documents.
	erasedByStep disposition = iota + 1
	// pendingEraser: the collection belongs to a slice that has not shipped its Eraser yet (order: media, engagement, notifications, reports).
	// Allowed only while no code path writes it; the emulator
	// sweep fails the day one does without the Eraser.
	pendingEraser
	// notPersonal: holds no user data, or only what the Q10 allowlist accepts (platform records with a TTL).
	notPersonal
)

// collectionRow is one line of the table.
type collectionRow struct {
	Name string
	// Sub marks a subcollection (users/{uid}/<Name>); it is scanned with a collection-group query.
	Sub         bool
	Disposition disposition
	// Step is the registered deletion step for erasedByStep (identity.Lifecycle.StepNames), or "identity" for the
	// built-in identity step.
	Step string
	// Section is the export section that carries the data ("" when the data is not exported, with ExportNote why).
	Section    string
	ExportNote string
	// Owner is the module (and slice for pendingEraser rows).
	Owner string
	Cite  string
}

// lifecycleCollections is the table: every collection in the data model plus the ones the code names
// today. A slice that adds a collection adds its row in its own PR.
var lifecycleCollections = []collectionRow{
	{Name: "billingCustomers", Disposition: erasedByStep, Step: "billing_bindings", Section: "billing_bindings", Owner: "billing", Cite: "ADR-0011 Q1; runbook docs/design/SUBSCRIPTIONS.md: binding erasure also removes the verified snapshot; export omits private provider identifiers"},
	{Name: "billingCustomerOwners", Disposition: erasedByStep, Step: "billing_bindings", ExportNote: "private reverse identity mapping, removed with the forward binding and never exported", Owner: "billing", Cite: "ADR-0011 Q1; runbook docs/design/SUBSCRIPTIONS.md: paired transactional binding erasure"},
	{Name: "articles", Disposition: erasedByStep, Step: "articles", Section: "articles", Owner: "articles", Cite: "ADR-0011 Q1/Q10: article eraser and export cover owned drafts and published bodies"},
	{Name: "rankingsProfiles", Disposition: erasedByStep, Step: "rankings", Section: "rankings", Owner: "rankings", Cite: "ADR-0011 Q1/Q10: DPDP opt-in regional leaderboard profile; erased and exported on account lifecycle"},
	{Name: "rankingsDaily", Disposition: erasedByStep, Step: "rankings", Section: "rankings", Owner: "rankings", Cite: "ADR-0011 Q1/Q10: 45-day TTL per-creator daily breakdown; erased and exported on account lifecycle"},
	{Name: "rankingsUserRanks", Disposition: erasedByStep, Step: "rankings", ExportNote: "derived rank cache rebuilt on rollup (35-day TTL), erased on account deletion", Owner: "rankings", Cite: "ADR-0011 Q1/Q10: regional ranking derived rank cache"},
	{Name: "rankingsEvents", Disposition: erasedByStep, Step: "rankings", ExportNote: "Actor and creator award rows are erased. Internal anti-gaming records are excluded from export. TTL applies to cap counters.", Owner: "rankings", Cite: "ADR-0011 Q10: regional ranking anti-gaming deduplication ledger (35-day TTL)"},
	{Name: "rankingsMeta", Disposition: notPersonal, ExportNote: "rollup lease and the list of published board keys, no user data", Owner: "rankings", Cite: "ADR-0011 Q10: regional ranking rollup bookkeeping"},
	{Name: "rankingsSnapshots", Disposition: notPersonal, ExportNote: "materialized public Top-10 regional snapshots", Owner: "rankings", Cite: "ADR-0011 Q10: regional ranking public Top-10 snapshot cache"},
	// Full Story (stories module, behind FEATURE_FULL_STORY). stories/{storyId} {title, status, creatorId, flaggedUrls, ...},
	// storyNodes/{nodeId} {storyId, authorId, summary, sourceUrl, counters}, storyNodeVotes/{nodeId_uid} {userId, vote,
	// reported}. The "stories" step withdraws the user's votes and reports (adjusting the counters), deletes their notes
	// with every vote on them, and clears creatorId on the stories they opened (the story stays: other people's notes are theirs).
	{Name: "stories", Disposition: erasedByStep, Step: "stories", Section: "stories", Owner: "stories", Cite: "Full Story spec 2026-12; erasure and export follow the ADR-0011 Q1 pattern: creatorId cleared, stories named in the export"},
	{Name: "storyNodes", Disposition: erasedByStep, Step: "stories", Section: "stories", Owner: "stories", Cite: "Full Story spec 2026-12: user-written context notes, deleted and exported on account lifecycle (ADR-0011 Q1)"},
	{Name: "storyNodeVotes", Disposition: erasedByStep, Step: "stories", Section: "stories", Owner: "stories", Cite: "Full Story spec 2026-12: helpfulness votes and reports, withdrawn and exported on account lifecycle (ADR-0011 Q1)"},
	{Name: "storyVoters", Disposition: erasedByStep, Step: "stories", ExportNote: "anti-brigading voter standing (shadow-mute flag, rejected-upvote count) set by operators; trust-and-safety state, not exported", Owner: "stories", Cite: "Full Story anti-brigading add-on 2026-12; ADR-0011 Q1 erasure"},
	{Name: "storyVoteClaims", Disposition: erasedByStep, Step: "stories", ExportNote: "per-node keyed hashes of a device or network that already voted (no raw IP or device id); trust-and-safety state, not exported", Owner: "stories", Cite: "Full Story anti-brigading add-on 2026-12; ADR-0011 Q1 erasure"},
	{Name: "storyRewardEvents", Disposition: erasedByStep, Step: "stories", Section: "stories", Owner: "stories", Cite: "Full Story quick form and rewards 2026-12: the append-only ledger of an account's context points; erasure and export follow ADR-0011 Q1"},
	{Name: "storyContributors", Disposition: erasedByStep, Step: "stories", Section: "stories", Owner: "stories", Cite: "Full Story quick form and rewards 2026-12: an account's running totals (points, tier, people helped); erasure and export follow ADR-0011 Q1"},
	{Name: "storyReadCounts", Disposition: notPersonal, ExportNote: "opens of a story per 5-minute window, a number with no account in it, deleted when folded", Owner: "stories", Cite: "ADR-0011 Q10: Full Story people-helped counters"},
	{Name: "users", Disposition: erasedByStep, Step: "users_doc", Section: "profile", Owner: "identity", Cite: "ADR-0011 Q1 step 7 (users/{uid} last)"},
	{Name: "private", Sub: true, Disposition: erasedByStep, Step: "identity", ExportNote: "reserved for PII, none at Stage 0 (ADR-0003 row users/{uid}/private)", Owner: "identity", Cite: "ADR-0011 Q1 step 5"},
	{Name: "handles", Disposition: erasedByStep, Step: "identity", Section: "profile", Owner: "identity", Cite: "ADR-0011 Q1 step 5 (only when owned by the uid); replaced by an ownerless 14-day hold, removed by TTL on expireAt"},
	// PublicIds/{publicId} {uid, createdAt}: the lookup of the account's public id (identity/publicid.go). The identity
	// step deletes it (only when it names the uid) before users/{uid} goes; no tombstone (128 random bits, create-only
	// mint, never reissued). The id itself is exported in the profile section (profile.publicId).
	{Name: "publicIds", Disposition: erasedByStep, Step: "identity", Section: "profile", Owner: "identity", Cite: "erasure and export follow the ADR-0011 Q1 pattern (step 5, owner-checked like handles); public id design owner-approved 2026-11-17, ADR pending"},
	{Name: "exports", Disposition: erasedByStep, Step: "identity", ExportNote: "the export file itself", Owner: "identity", Cite: "ADR-0011 Q1 step 5 (objects first, then docs)"},
	{Name: "quotas", Disposition: erasedByStep, Step: "identity", ExportNote: "operational counters, not user content", Owner: "platform", Cite: "ADR-0011 Q1 step 5"},
	{Name: "privacy", Disposition: erasedByStep, Step: "identity", ExportNote: "protectedAuthors lists other users, so the uid entry is removed (ArrayRemove) and the doc is never exported", Owner: "identity", Cite: "ADR-0025 D2, D11"},
	{Name: "sharedDailyCaps", Disposition: notPersonal, ExportNote: "shared daily rate-limit counters: a count and an expireAt; the doc id holds a hash of the key, never a uid (48 h TTL)", Owner: "platform", Cite: "ADR-0011 Q10: operational counter with a TTL, no user content (shared daily caps 2026-12-09, RATE_LIMIT_SHARED_DAILY_CAPS)"},
	{Name: "idempotency", Disposition: notPersonal, ExportNote: "24 h TTL key records", Owner: "platform", Cite: "ADR-0011 Q10 (a): uid until the 24 h TTL"},
	{Name: "graph", Disposition: erasedByStep, Step: "graph", Section: "graph", Owner: "graph", Cite: "ADR-0011 Q1 step 3, ADR-0008 purge"},
	{Name: "follows", Disposition: erasedByStep, Step: "graph", Section: "graph", Owner: "graph", Cite: "ADR-0011 Q1 step 3, ADR-0008 purge"},
	{Name: "posts", Disposition: erasedByStep, Step: "posts", Section: "posts", Owner: "posts", Cite: "ADR-0011 Q1 step 2, ADR-0010 purge"},
	// One step erases the user's devices and token index, their own notifications and the rows other
	// users hold about them (collection-group array-contains on actorIds).
	{Name: "notifications", Sub: true, Disposition: erasedByStep, Step: "notifications", Section: "notifications", Owner: "notifications", Cite: "ADR-0017 D10, ADR-0011 Q1"},
	{Name: "devices", Sub: true, Disposition: erasedByStep, Step: "notifications", ExportNote: "FCM tokens are never exported; platform and timestamps are in the notifications section", Owner: "notifications", Cite: "ADR-0017 D1, D10"},
	{Name: "settings", Sub: true, Disposition: erasedByStep, Step: "notifications", Section: "notifications", Owner: "notifications", ExportNote: "", Cite: "ADR-0017 D10 extended by F6: users/{uid}/settings/notifications is deleted in purge step 0 and exported under the notifications section's settings key"},
	{Name: "deviceTokens", Disposition: erasedByStep, Step: "notifications", ExportNote: "reverse index sha256(token) -> uid; the token itself is never exported", Owner: "notifications", Cite: "ADR-0017 D1, D10"},

	// Declared in the data model, no code yet.
	// FollowRequests/{followerId}_{followeeId} holds {followerId, followeeId, createdAt}, both uids of
	// a pending request. The `follow_requests` step (graph.RequestEraser, BeforeIdentity after bookmarks) deletes the docs
	// on both sides and removes the deleted uid from each requester's graph.requested; the section lists sent and received.
	{Name: "followRequests", Disposition: erasedByStep, Step: "follow_requests", Section: "follow_requests", Owner: "graph", Cite: "ADR-0025 D11"},
	{Name: "followChurn", Disposition: erasedByStep, Step: "follow_requests", ExportNote: "operational anti-churn counter (one pair, one IST day; 48 h TTL), not user content", Owner: "graph", Cite: "ADR-0025 D11 (the follow_requests step also purges these); Creator Studio follower-stats fix 2026-12-09"},
	// One `engagement` step erases the user's likes and reposts (each with its post's counter) and
	// userLikes/{uid}; the posts step also removes the copies of the user's content inside other users' docs.
	{Name: "likes", Disposition: erasedByStep, Step: "engagement", Section: "engagement", Owner: "engagement", Cite: "ADR-0018 D7, ADR-0011 Q1"},
	{Name: "reposts", Disposition: erasedByStep, Step: "engagement", Section: "engagement", Owner: "engagement", Cite: "ADR-0018 D7, ADR-0011 Q1"},
	// postShares/{postId}_{uid} {postId, uid, createdAt}: one marker per account per post shared (direct message or outside
	// share; no channel, conversation or recipient). The same step deletes each marker with its post's shareCount -1; the
	// section lists them as "shares".
	{Name: "postShares", Disposition: erasedByStep, Step: "engagement", Section: "engagement", Owner: "engagement", Cite: "ADR-0018 D7 (the likes erasure it mirrors), shares design 2026-11-13 §3.3 (owner decisions Q4, Q8)"},
	{Name: "userLikes", Disposition: erasedByStep, Step: "engagement", ExportNote: "a cache of the likes and reposts sections (post ids only)", Owner: "engagement", Cite: "ADR-0018 D7, ADR-0011 Q1"},
	{Name: "media", Disposition: erasedByStep, Step: "media", Section: "media", Owner: "media", Cite: "ADR-0005, ADR-0011 Q1 (P4 media Eraser: objects first, then documents)"},
	{Name: "reports", Disposition: erasedByStep, Step: "reports", Section: "reports", Owner: "moderation (P7)", Cite: "ADR-0016 D5 (reporterId cleared; reports about the user kept until resolved + 90 d), ADR-0011 Q1"},
	{Name: "moderationCases", Disposition: erasedByStep, Step: "reports", ExportNote: "moderation queue entry derived from the reports about one target (counts, severity, claim); cases about the deleted account are deleted and its uid as claimant or resolver replaced; not exported", Owner: "moderation", Cite: "runbook docs/runbooks/moderation-staff-and-audit.md; ADR-0016 D5; ADR-0011 Q1 erasure"},
	{Name: "enforcements", Disposition: erasedByStep, Step: "reports", ExportNote: "moderation decisions about the account (kind, rule, dates, appeal); the subject reads them in the app (GetMyEnforcements); deleted with the account, and its uid as issuing or deciding moderator replaced; not exported", Owner: "moderation", Cite: "runbook docs/runbooks/moderation-staff-and-audit.md; ADR-0011 Q1 erasure"},
	{Name: "accountRestrictions", Disposition: erasedByStep, Step: "reports", ExportNote: "derived summary of the account's live restrictions (end times only), rebuilt from enforcements; deleted with the account; not exported", Owner: "moderation", Cite: "runbook docs/runbooks/moderation-staff-and-audit.md; ADR-0011 Q1 erasure"},
	{Name: "staffRoles", Disposition: erasedByStep, Step: "reports", ExportNote: "trust-and-safety staff role (role, grantedBy, grantedAt) deleted on account deletion; operational access record, not exported", Owner: "moderation", Cite: "runbook docs/runbooks/moderation-staff-and-audit.md; ADR-0011 Q1 erasure"},
	{Name: "moderationAudit", Disposition: erasedByStep, Step: "reports", ExportNote: "append-only trust-and-safety decision log; the deleted account's uid is replaced with \"deleted\" as actor or target, the decision record stays; not exported", Owner: "moderation", Cite: "runbook docs/runbooks/moderation-staff-and-audit.md; ADR-0011 Q1 erasure"},
	// A log keyed by post id (state, createdAt, expireAt) whose entries carry
	// the post author's uid (authorId, a pseudonymous link) so readers can scope them per feed. The posts step deletes
	// them by authorId (PurgeUser phase 2); the 32-day TTL is only the backstop, so no residue allowlist entry exists.
	// Security L-6: reports/{id}/evidence/message holds the copied text of a MESSAGE report (empty for undecodable evidence),
	// its expireAt and, since E2EE plan 3 Task 7, sharedPostId (a post id) and the flags encrypted, verified and undecodable;
	// no field is a uid. A TTL on the collection group deletes it 180 days after filing, or by resolved + 90 days.
	// PurgeReporter keeps no reference to it; nothing in it names the reporter, so there is nothing to erase at account
	// deletion (the disposition is unchanged by the new fields).
	{Name: "evidence", Sub: true, Disposition: notPersonal, Owner: "moderation", Cite: "ADR-0016 note 2026-10-30 (W7-36): message text, a shared post id and flags (encrypted, verified, undecodable), no uid field, TTL <= 180 d; E2EE plan 3 Task 7"},
	{Name: "postRemovals", Disposition: erasedByStep, Step: "posts", ExportNote: "operator-internal moderation log (post id, state, timestamps, author uid); not user content, not exported", Owner: "posts", Cite: "ADR-0016 amendment 2026-10-18 (b), ADR-0011 Q10"},
	// Scheduled posts live under users/{uid}/scheduled, a subcollection that deleting users/{uid}
	// does not remove. The `scheduled` step (posts.ScheduledEraser, BeforeIdentity after reports) deletes every
	// document; the export section lists every document and the draft wherever one is still held. The documents hold
	// only the owner's data (no other user's uid, D2 copies none), so no residue allowlist entry exists.
	{Name: "scheduled", Sub: true, Disposition: erasedByStep, Step: "scheduled", Section: "scheduled", Owner: "posts", Cite: "ADR-0021"},
	// Bookmarks live under users/{uid}/bookmarks as {createdAt} keyed by the post id, a subcollection
	// that deleting users/{uid} does not remove. The `bookmarks` step (engagement.BookmarkEraser, BeforeIdentity after
	// scheduled) deletes every document and clears userLikes.bookmarks; the export section lists post id and time. The
	// documents hold only the owner's data (no other user's uid), so no residue allowlist entry exists, and a post's
	// deletion fans nothing out to its bookmarkers (the owner's list hides and prunes the row).
	{Name: "bookmarks", Sub: true, Disposition: erasedByStep, Step: "bookmarks", Section: "bookmarks", Owner: "engagement", Cite: "ADR-0023 D6, D8"},
	// PollVotes/{postId}_{uid} is a top-level collection of {postId, uid, choice, createdAt, expireAt}. The
	// `poll_votes` step (engagement.PollVoteEraser, BeforeIdentity, appended after messaging) deletes every vote the user cast
	// (`uid ==`, pages of 500); the export section lists post id, choice and time. Counts on the posts stay as anonymous totals (F6),
	// and a vote on a deleted poll post names only its voter and expires by TTL. userLikes.pollVotes goes with the userLikes row.
	{Name: "pollVotes", Disposition: erasedByStep, Step: "poll_votes", Section: "poll_votes", Owner: "engagement", Cite: "ADR-0029 D8"},
	// Direct messages. `conversations/{convId}` (root; participants hold both uids) with its
	// `messages` subcollection and the per-user `dmInbox` and `dmRequests` entries, none of which deleting users/{uid}
	// removes. The `messaging` step (messaging.Eraser, BeforeIdentity after follow_requests) marks the conversation gone,
	// tombstones the user's messages, rewrites the peer's entry, deletes the user's own entries and, when both
	// participants are gone, the whole tree; the `messages` section exports own messages in full and received ones as time
	// and "received". quotas.dmNew is covered by the `quotas` row. The step also replaces the deleted uid by messaging.DeletedUID in a
	// surviving peer's copy (participants, gone, requestFrom/To, the tombstones' senderId, the peer entry's peerId), so
	// the sweep needs and has no residue allowlist entry for these collections.
	{Name: "conversations", Disposition: erasedByStep, Step: "messaging", Section: "messages", Owner: "messaging", Cite: "ADR-0027 D8"},
	{Name: "messages", Sub: true, Disposition: erasedByStep, Step: "messaging", Section: "messages", Owner: "messaging", Cite: "ADR-0027 D8"},
	{Name: "dmInbox", Sub: true, Disposition: erasedByStep, Step: "messaging", Section: "messages", Owner: "messaging", Cite: "ADR-0027 D8"},
	{Name: "dmRequests", Sub: true, Disposition: erasedByStep, Step: "messaging", Section: "messages", Owner: "messaging", Cite: "ADR-0027 D8"},
	// End-to-end encrypted conversations (E2EE plan 3; gate item "lifecycle guard table" owner-approved 2026-11-18).
	// conversations/{id}/commits/{gen_epoch} {data (opaque MLS commit), senderId, gen, epoch, createdAt, expireAt} and
	// users/{uid}/dmWelcomes/{id} {deviceId, convId, gen, epoch, data (opaque MLS Welcome), createdAt, expireAt}, both
	// written since plan 3 Task 4 (mls_init) and expiring 30 days after creation (TTL policy applied by the owner). The
	// `messaging` step (plan 3 Task 8): a commit record whose sender is the deleted user gets senderId = DeletedUID while the
	// peer lives (paged, in the rewrite phase, before the conversation itself is rewritten), and every commit record is
	// deleted with the conversation tree once both participants are gone (DeleteTreePage, children before the document);
	// every document under the user's own dmWelcomes is deleted (paged, the last phase of the step). A welcome the user's
	// own commit left in a PEER's dmWelcomes holds no uid of the user (the peer's device id, the conversation id hash, the
	// pair, opaque bytes) and stays until its 30-day expiry, which is why the sweep finds nothing there. Neither is
	// exported: opaque MLS protocol records the user cannot read. Seeded proof: account_lifecycle_messaging_e2ee_integration_test.go.
	{Name: "commits", Sub: true, Disposition: erasedByStep, Step: "messaging", ExportNote: "opaque MLS commit records the user cannot read, not exported; when the messages section holds an encrypted message it notes that encrypted messages can only be read on the user's devices", Owner: "messaging", Cite: "ADR-0027 D8 (the messaging step); E2EE DM design 2026-11-18, plan 3 Tasks 4 and 8 (owner-approved right-to-delete path), ADR pending"},
	{Name: "dmWelcomes", Sub: true, Disposition: erasedByStep, Step: "messaging", ExportNote: "opaque MLS Welcomes encrypted to the user's devices, expiring after 30 days, not exported", Owner: "messaging", Cite: "ADR-0027 D8 (the messaging step); E2EE DM design 2026-11-18, plan 3 Tasks 4 and 8 (owner-approved right-to-delete path), ADR pending"},
	// Plaintext group chats (FEATURE_GROUPS, 2026-12): groups/{gid} {name, members[], admins[], joinedAt and unread keyed by
	// member uid, createdBy, last.senderId} and its groupMessages/{msgId} {senderId, text, targets[] naming members}. The
	// `messaging` step's groups phase (messaging/groups_eraser.go, after the welcomes) blanks the user's messages (senderId =
	// DeletedUID, text deleted) and replaces their uid by DeletedUID in system lines' targets, then removes them from the
	// group (members, admins, joinedAt, unread; createdBy and last.senderId become DeletedUID) and writes a "left" line by
	// DeletedUID; a group they are alone in is deleted with its messages. In groups they had left or were removed from
	// (users/{uid}/groupReads/state left[]) the same traces go. The `messages` section exports each group's
	// name and join time with the user's own messages. Seeded proof: messaging/groups_integration_test.go.
	{Name: "groups", Disposition: erasedByStep, Step: "messaging", Section: "messages", Owner: "messaging", Cite: "ADR-0027 D8 (the messaging step); group chats design 2026-12-10, plaintext first (owner decision)"},
	{Name: "groupMessages", Sub: true, Disposition: erasedByStep, Step: "messaging", Section: "messages", Owner: "messaging", Cite: "ADR-0027 D8 (the messaging step); group chats design 2026-12-10, plaintext first (owner decision)"},
	// Encrypted groups (groups_mls.go): groupCommits/{pair} {data, senderId, senderDevice} under the group, groupWelcomeData/{id} {data}
	// under the group, and users/{uid}/groupWelcomes/{device+group} pointers. Commits and welcome data go with the group
	// tree; the step deletes the user's own groupWelcomes; a commit's senderId and senderDevice of an erased user are protocol
	// history kept with the group until its 30-day expiry. Opaque MLS records the user cannot read: not exported.
	{Name: "groupCommits", Sub: true, Disposition: erasedByStep, Step: "messaging", ExportNote: "opaque MLS commit records of a group, not exported", Owner: "messaging", Cite: "ADR-0027 D8 (the messaging step); group chats design 2026-12-10, end-to-end encrypted groups (owner decision)"},
	{Name: "groupWelcomeData", Sub: true, Disposition: erasedByStep, Step: "messaging", ExportNote: "opaque MLS Welcomes of a group, expiring after 30 days, not exported", Owner: "messaging", Cite: "ADR-0027 D8 (the messaging step); group chats design 2026-12-10, end-to-end encrypted groups (owner decision)"},
	{Name: "groupReads", Sub: true, Disposition: erasedByStep, Step: "messaging", ExportNote: "one document of read marks and of groups left (group ids and counts), not content; the groups themselves are in the messages section", Owner: "messaging", Cite: "docs/audits/firestore-performance-2026-12-23.md P1-3; ADR-0027 D8 (the messaging step)"},
	{Name: "groupWelcomes", Sub: true, Disposition: erasedByStep, Step: "messaging", ExportNote: "pointers to opaque MLS Welcomes for the user's devices, not exported", Owner: "messaging", Cite: "ADR-0027 D8 (the messaging step); group chats design 2026-12-10, end-to-end encrypted groups (owner decision)"},
	// Message archives (archives.go): users/{uid}/messageArchives/{id} {sender, target, welcome, header}: an offer of one device
	// of the user to another. The step deletes them after the group welcomes, and with them the keys of the files, whose
	// ciphertext objects the chat-media bucket deletes after 30 days. The user cannot read them: not exported.
	{Name: "messageArchives", Sub: true, Disposition: erasedByStep, Step: "messaging", ExportNote: "encrypted offers between the user's own devices, expiring after 7 days, not exported", Owner: "messaging", Cite: "ADR-0027 D8 (the messaging step); messages plan P3.1"},
	// Lists/{listId} (ownerId, memberIds[] holding other users' uids). Deleting users/{uid} removes none of it. The
	// `lists` step (lists.Eraser, BeforeIdentity after messaging) deletes the user's own lists and then removes the uid from every other
	// list that names it (memberIds array-contains, ArrayRemove, LastUpdateTime precondition), so the sweep finds no ownerId or memberIds
	// residue and needs no allowlist entry. The `lists` section exports the user's own lists with member ids; lists the user is a member
	// of belong to their owners and are not exported. quotas.listCreates and listAdds are covered by the `quotas` row.
	{Name: "lists", Disposition: erasedByStep, Step: "lists", Section: "lists", Owner: "lists", Cite: "ADR-0030 D8"},
	{Name: "listFollows", Disposition: erasedByStep, Step: "lists", Section: "lists", Owner: "lists", Cite: "ADR-0030 D8; follower markers erased with their counts on account delete, removed with the list on list delete, exported in the lists section"},
	// Communities/{cid} (ownerId, moderatorIds[], modlog[] with actor and target uids), its communityMembers
	// subcollection (uid, state) and communityMemberships/{uid} (doc id = uid; joined, owned, banned, modlogged). Deleting users/{uid} removes
	// none of it. The `communities` step (communities.Eraser, BeforeIdentity after poll_votes) reads the memberships doc and, per community
	// of joined, owned, banned and modlogged, in one transaction deletes the member doc (memberCount -1 when it was JOINED), removes the uid
	// from moderatorIds, hands an owned community to the first ACTIVE moderator (or archives it and clears ownerId) and replaces the uid in
	// every modlog entry by `_deleted`; then it deletes the memberships doc. So the sweep finds no ownerId, moderatorIds, modlog (actor,
	// target) or uid residue and needs no allowlist entry. The `communities` section exports the user's memberships, owned communities and
	// own moderation actions, and no other user's uid. communityMembers is a subcollection of communities (not of users/{uid}): the sweep
	// scans it as a collection group, keyed on the collection id, which is why it is not named `members`.
	{Name: "communities", Disposition: erasedByStep, Step: "communities", Section: "communities", Owner: "communities", Cite: "ADR-0031 D9"},
	{Name: "communityMembers", Sub: true, Disposition: erasedByStep, Step: "communities", Section: "communities", Owner: "communities", Cite: "ADR-0031 D9"},
	{Name: "communityMemberships", Disposition: erasedByStep, Step: "communities", Section: "communities", Owner: "communities", Cite: "ADR-0031 D9"},
	// Beacons/{beaconId} (organiserId), its beaconParticipants subcollection (doc id = uid, field uid) and
	// users/{uid}/beaconMemberships/{beaconId} (beaconId, role, state, times; never another user's uid, R3). Deleting users/{uid}
	// removes none of it. The `beacons` step (beacons.Eraser, BeforeIdentity after communities) deletes the user's organised beacons
	// with their participant docs, then the participant docs the user's membership rows name, then the membership rows; so the sweep
	// finds no organiserId, uid or doc-id residue and needs no allowlist entry. A participant's membership row that points at an
	// erased organiser's beacon dangles without a uid and is dropped lazily. The `beacons` section exports organised beacons and the
	// user's memberships. beaconParticipants is a subcollection of beacons (not of users/{uid}): the sweep scans it as a collection
	// group, keyed on the collection id, which is why it is not named `participants`.
	{Name: "beacons", Disposition: erasedByStep, Step: "beacons", Section: "beacons", Owner: "beacons", Cite: "ADR-0032 (Beacons; docs/beacons-plan.md section 5 until the ADR is written)"},
	{Name: "beaconParticipants", Sub: true, Disposition: erasedByStep, Step: "beacons", Section: "beacons", Owner: "beacons", Cite: "ADR-0032 (Beacons; docs/beacons-plan.md section 5 until the ADR is written)"},
	{Name: "beaconMemberships", Sub: true, Disposition: erasedByStep, Step: "beacons", Section: "beacons", Owner: "beacons", Cite: "ADR-0032 (Beacons; docs/beacons-plan.md section 5 until the ADR is written)"},
	// users/{uid}/beaconStats/hosted {hosted}: how many public plans the user has hosted (a number, no id), and
	// users/{uid}/beaconStats/saved {plans}: the plans they saved (beacon id to end). The `beacons` step deletes both with the
	// last page of memberships; the `beacons` section exports them.
	{Name: "beaconStats", Sub: true, Disposition: erasedByStep, Step: "beacons", Section: "beacons", Owner: "beacons", Cite: "ADR-0032 (Beacons; docs/design/BEACONS.md, Hosted plans and Saved plans)"},
	// Outbox/{kind}:{key} (pkg/platform/outbox) holds a durable follow-up of a committed change: kind, key (a post id), the
	// uid the item is about, an opaque payload (for post_delete: uid, post id, media ids), attempts and times, with a 30-day
	// expireAt TTL backstop. The `outbox` step (BeforeIdentity, appended after beacons) deletes every item with uid == the
	// deleted user, so the sweep finds no residue; nothing is exported (an operational pointer, not user content).
	// F1 post views. users/{uid}/impressions/{day} {day, posts, createdAt, expireAt}: the viewer's dedupe record,
	// 48 h TTL, deleted by the `impressions` step (TTL is too late to count as erasure). posts/{id}/viewShards/{n} {count}
	// and viewDirty/{window}_{postId} {postId, window} hold counts and post ids only, never a viewer: the shards go with
	// their post (posts step, post_delete), the markers are deleted by the view rollup. Hot posts' engagement counter
	// shards (likeCount, repostCount, shareCount) are fields on the same viewShards docs, and their markers
	// viewDirty/c{window}_{postId} {postId, counterWindow} likewise hold a post id and a window only (hot counters
	// design 2026-11-14): no new collection, no new delete path.
	{Name: "impressions", Sub: true, Disposition: erasedByStep, Step: "impressions", ExportNote: "short-lived view dedupe records (post id and IST day, 48 h TTL), not user content; not exported", Owner: "engagement", Cite: "erasure follows the ADR-0011 Q1 pattern; F1 post views brief 2026-11-09 and owner decisions 2026-11-14, ADR pending"},
	// F2 creator insights. users/{uid}/dailyStats/{yyyymmdd} {date, impressions, engagements, followersGained,
	// followersLost, expireAt}: the creator's own daily numbers (no other user named), 400-day TTL, deleted by the
	// `daily_stats` step and exported in the `daily_stats` section (owner decision 2026-11-15).
	{Name: "dailyStats", Sub: true, Disposition: erasedByStep, Step: "daily_stats", Section: "daily_stats", Owner: "identity", Cite: "erasure and export follow the ADR-0011 Q1 pattern; F2 creator insights design 2026-11-15 (owner-approved right-to-delete path), ADR pending"},
	{Name: "viewShards", Sub: true, Disposition: notPersonal, ExportNote: "view counter shards under posts/{id}: counts only, no viewer; the post's viewCount is in the posts section", Owner: "posts", Cite: "ADR-0011 Q10: no user data (F1 post views brief 2026-11-09: no per-viewer list, ever), ADR pending"},
	{Name: "viewRollup", Disposition: notPersonal, ExportNote: "one state doc (lastRunAt) of the view rollup gate, no user data", Owner: "posts", Cite: "ADR-0011 Q10: no user data (F1 post views brief 2026-11-09), ADR pending"},
	// hotCounters/{family}_{id}_{shard} {family, id, n} (pkg/platform/hotcount): a change of a very popular account's follower
	// count (or a community's or list's) that is not on its document yet. The id is the account's; the identity step deletes
	// the documents together with users/{uid}, and the five-minute fold removes any whose parent is gone.
	{Name: "hotCounters", Disposition: erasedByStep, Step: "identity", ExportNote: "a number that is moved into followersCount within minutes; the count itself is in the profile section", Owner: "graph", Cite: "docs/audits/firestore-performance-2026-12-23.md P1-2, P2-5; erasure follows the ADR-0011 Q1 pattern"},
	{Name: "viewDirty", Disposition: notPersonal, ExportNote: "rollup markers: a post id and a 5-minute window, no user data, deleted by the rollup", Owner: "posts", Cite: "ADR-0011 Q10: no user data (F1 post views brief 2026-11-09), ADR pending"},
	// postCounterReleases/{postId}_{reply|quote} {targetId} holds two post ids and nothing else: a deleted reply's or quote's
	// pending replyCount or quoteCount release, deleted by the release itself (Posts audit P2-1).
	{Name: "postCounterReleases", Disposition: notPersonal, ExportNote: "pending counter releases: two post ids, no user data, deleted when the release runs", Owner: "posts", Cite: "ADR-0011 Q10: no user data (Posts audit P2-1, 2026-12-13)"},
	{Name: "outbox", Disposition: erasedByStep, Step: "outbox", ExportNote: "operational work items (kind, post id, uid, attempts); not user content, not exported", Owner: "platform", Cite: "erasure follows the ADR-0011 Q1 pattern; collection, step and TTL owner-approved 2026-11-08 (Task 9), ADR pending"},
	{Name: "waitlist", Disposition: notPersonal, ExportNote: "pre-launch landing-page signups (email, store, source); no uid, never linked to an account, so not in an account export", Owner: "waitlist", Cite: "runbook docs/runbooks/WAITLIST_LAUNCH.md: account-independent list; an erasure request is served by opsctl waitlist remove"},
	{Name: "admin", Disposition: notPersonal, Owner: "admin", Cite: "ADR-0003 data model (feature flags, SafeSearch counter)"},
	// Trends/current holds tags and counts only (distinct authors are counted in memory and never
	// persisted), and trends/hidden holds the operator hide list as folded tag keys: no uid, no actor. So there is
	// no uid to erase and nothing to export.
	{Name: "trends", Disposition: notPersonal, ExportNote: "tags and counts only (trends/current), folded tag keys (trends/hidden); no uid; not exported", Owner: "search", Cite: "ADR-0028 D6, note 2026-10-31"},
	// Location (design 2026-11-15). users/{uid}/locationArea/current {areaId, purposes, consentCopyVersion, adultConfirmedAt,
	// consentedAt, updatedAt, changesDay, changesToday} (no TTL: a deliberate choice lives until ClearArea; the two counters
	// are the day's area change count, not history) and users/{uid}/locationConsents/{snowflake}
	// {purpose, action, copyVersion, adultConfirmed, at} (append-only, no area id). Deleting users/{uid} removes neither; the
	// `location` step (BeforeIdentity, appended last, after daily_stats) deletes the area doc, then the consent log in pages,
	// and the `location` section exports both (DPDP: erased and exported with the account).
	{Name: "locationArea", Sub: true, Disposition: erasedByStep, Step: "location", Section: "location", Owner: "location", Cite: "erasure and export follow the ADR-0011 Q1 pattern; location design 2026-11-15 section 4.2 (owner DPDP line: erased and exported with the account); record docs/design/LOCATION.md"},
	{Name: "locationConsents", Sub: true, Disposition: erasedByStep, Step: "location", Section: "location", Owner: "location", Cite: "erasure and export follow the ADR-0011 Q1 pattern; location design 2026-11-15 section 4.2 (owner DPDP line: erased and exported with the account); record docs/design/LOCATION.md"},
	// Key directory (E2EE DM design 2026-11-18, 7.9). users/{uid}/keyDevices/{deviceId} {signatureKey, createdAt, lastSeenAt,
	// lastResort, poolCount} and its keyPackages/{id} pool {data, createdAt}: public key material and opaque packages, no other
	// user's uid. Deleting users/{uid} removes neither; the `keys` step (BeforeIdentity, appended last, after location) deletes
	// each device's pool in pages and then the device, finding devices through the missing-document listing so pool documents
	// orphaned by a concurrent remove are erased as well. The `keys` section exports device id, times, pool size and whether a
	// last resort exists, never key bytes.
	{Name: "keyDevices", Sub: true, Disposition: erasedByStep, Step: "keys", Section: "keys", Owner: "keys", Cite: "erasure and export follow the ADR-0011 Q1 pattern; E2EE DM design 2026-11-18, 7.9 (owner-approved right-to-delete path), ADR pending"},
	{Name: "keyPackages", Sub: true, Disposition: erasedByStep, Step: "keys", Section: "keys", Owner: "keys", Cite: "erasure and export follow the ADR-0011 Q1 pattern; E2EE DM design 2026-11-18, 7.9 (owner-approved right-to-delete path), ADR pending"},
	// users/{uid}/keyDeviceRemovals/{deviceId} {removedAt, expireAt (TTL, removedAt + 90 days)}: the removed mark of a
	// REMOTE RemoveKeyDevice (security audit H1). Only the user's own device id (as the doc id) and two times, no other
	// user's uid. The `keys` step erases them as its second phase, after the last device, orphan marks included; the `keys`
	// section exports them as removed_devices.
	{Name: "keyDeviceRemovals", Sub: true, Disposition: erasedByStep, Step: "keys", Section: "keys", Owner: "keys", Cite: "erasure and export follow the ADR-0011 Q1 pattern; removal-server design 2026-11-23, 2.1 (owner-approved 2026-11-23: 90-day mark, right-to-delete as the keys step's phase 2), ADR pending"},
	// Explore "Not interested" (Explore feed RPC). users/{uid}/exploreHidden/{postId} {authorId, createdAt, expireAt (TTL,
	// createdAt + 90 days)}: the user's private hide signal, which names the hidden post's author (authorId, another user's
	// uid). Deleting users/{uid} does not remove it. The `explore_hidden` step (search.HiddenEraser, BeforeIdentity, appended
	// last after keys) deletes every document of the user in batches of 400, then every other user's document whose
	// authorId is the deleted uid (a collection-group query on the COLLECTION_GROUP index of exploreHidden.authorId, batches
	// of 400); the TTL is only the backstop, too late to count as erasure. The `explore_hidden` section exports post id and
	// time newest first (never the author id), as bookmarks does. So the sweep finds no owner or authorId residue and
	// needs no allowlist entry.
	{Name: "exploreHidden", Sub: true, Disposition: erasedByStep, Step: "explore_hidden", Section: "explore_hidden", Owner: "search", Cite: "erasure and export follow the ADR-0011 Q1 pattern (as bookmarks, ADR-0023 D6, D8); Explore feed RPC design, 2026-12-07"},
	// Anti-manipulation, trust & ethical engagement roadmap (Phases 2-5, all behind off-by-default flags):
	// - reporterStats/{uid}: internal abuse-triage reliability weights. FEATURE_REPORT_INTEGRITY decides whether they are used;
	//   every resolved case writes them.
	// - riskSignals/{hash}: keyed HMAC-SHA256 device/subnet/content counters with 7-day TTL, no raw PII (FEATURE_ACCOUNT_RISK).
	// - challenges/{id}, challenges/{id}/votes/{uid}, reviewers/{uid}, posts/{id}/modLog/{entryId}: classification
	//   challenges and sanitized public moderation logs (FEATURE_CONTENT_CHALLENGES).
	// - users/{uid}/engagement/streaks: useful-action streak counter (FEATURE_ETHICAL_ENGAGEMENT).
	{Name: "reporterStats", Disposition: erasedByStep, Step: "reports", ExportNote: "internal anti-brigading reliability weights keyed by uid; deleted with the account; not exported", Owner: "moderation", Cite: "ADR-0011 Q1 erasure (moderation.purgeReviewData)"},
	{Name: "riskSignals", Disposition: notPersonal, ExportNote: "keyed HMAC-SHA256 risk counters with 7-day TTL, no raw PII, not exported", Owner: "identity", Cite: "ADR-0011 Q10: ephemeral hashed abuse signals with 7-day TTL (Phase 3, FEATURE_ACCOUNT_RISK)"},
	{Name: "challenges", Disposition: erasedByStep, Step: "reports", ExportNote: "classification challenge records behind FEATURE_CONTENT_CHALLENGES; the decision stays, the deleted account's uid is cleared as challenger, author and reviewer; not exported", Owner: "moderation", Cite: "ADR-0011 Q1 erasure (moderation.purgeReviewData)"},
	{Name: "votes", Sub: true, Disposition: erasedByStep, Step: "reports", ExportNote: "peer reviewer challenge votes keyed by uid behind FEATURE_CONTENT_CHALLENGES; deleted with the account, the challenge keeps the count; not exported", Owner: "moderation", Cite: "ADR-0011 Q1 erasure (moderation.purgeReviewData)"},
	{Name: "reviewers", Disposition: erasedByStep, Step: "reports", ExportNote: "peer reviewer pool keyed by uid behind FEATURE_CONTENT_CHALLENGES; deleted with the account; not exported", Owner: "moderation", Cite: "ADR-0011 Q1 erasure (moderation.purgeReviewData)"},
	{Name: "modLog", Sub: true, Disposition: notPersonal, ExportNote: "sanitized public moderation timeline under posts/{id}/modLog, holds no UIDs", Owner: "moderation", Cite: "ADR-0011 Q10: sanitized public moderation log with zero UIDs (Phase 4, FEATURE_CONTENT_CHALLENGES)"},
	{Name: "engagement", Sub: true, Disposition: erasedByStep, Step: "engagement", ExportNote: "useful-action streak counters under users/{uid}/engagement/streaks behind FEATURE_ETHICAL_ENGAGEMENT; no code records one yet", Owner: "engagement", Cite: "erasure follows the ADR-0011 Q1 pattern (Phase 5, FEATURE_ETHICAL_ENGAGEMENT)"},
}

// gcsPrefixRow is one GCS object namespace.
type gcsPrefixRow struct {
	Bucket, Prefix string
	Disposition    disposition
	Step, Cite     string
}

var lifecycleGCSPrefixes = []gcsPrefixRow{
	{Bucket: "exports (private)", Prefix: "<exportId>.json", Disposition: erasedByStep, Step: "identity", Cite: "ADR-0011 Q1 step 5 (objects deleted before the exports docs); 7-day lifecycle rule as backstop"},
	{Bucket: "media (public-read)", Prefix: "m/<mediaId>[_t].<ext>", Disposition: erasedByStep, Step: "media", Cite: "ADR-0005, ADR-0011 Q1 (the media Eraser deletes by owner; the post_delete job deletes per post)"},
	{Bucket: "media-upload (private, 2-day lifecycle)", Prefix: "u/<uid>/<mediaId>[_t].<ext>", Disposition: erasedByStep, Step: "media", Cite: "ADR-0005 (the media Eraser deletes any leftover; the bucket lifecycle rule is the backstop)"},
	// Encrypted chat images (FEATURE_CHAT_MEDIA, messaging/chat_media.go): ciphertext the server cannot read, named by
	// conversation or group and a keyed digest, never by uid, so no step can find one user's objects. The bucket's 30-day
	// lifecycle rule (chat_media in infra/terraform/modules/media-buckets) removes every object.
	{Bucket: "chat-media (private, 30-day lifecycle)", Prefix: "chat/{c/<conversationId>|g/<groupId>}/<digest>", Disposition: notPersonal, Cite: "ADR-0027 D8 (end-to-end ciphertext keyed by conversation, not uid; removed by the 30-day bucket lifecycle rule)"},
}

// residueAllowance is one thing a post-deletion sweep may still find that mentions the deleted uid. Everything else
// the sweep finds is a defect. A new entry needs a recorded design decision and a privacy-policy update in the
// same PR.
type residueAllowance struct {
	Collection string
	// Field is the top-level field that may hold the uid ("" = any field of that collection).
	Field string
	Cite  string
}

var residueAllowlist = []residueAllowance{
	{Collection: "idempotency", Cite: "ADR-0011 Q10 (a): idempotency/* uid until its 24 h TTL"},
	{Collection: "graph", Field: "muted", Cite: "ADR-0011 Q10 (b): other users' muted[] (lazy clean-up, ADR-0008 T27)"},
	{Collection: "graph", Field: "blocked", Cite: "ADR-0011 Q10 (b): other users' blocked[] (lazy clean-up, ADR-0008 T27)"},
	{Collection: "posts", Field: "mentionIds", Cite: "ADR-0011 Q10 (c): mentions in others' posts (runbook 3b, P6 ADR)"},
	{Collection: "posts", Field: "mentions", Cite: "ADR-0011 Q10 (c): mentions in others' posts (runbook 3b, P6 ADR)"},
	{Collection: "reports", Field: "targetOwnerId", Cite: "ADR-0016 D5: reports about the account are kept as safety evidence until resolved + 90 d (TTL)"},
	{Collection: "reports", Field: "targetId", Cite: "ADR-0016 D5: an ACCOUNT report's target id is the uid; kept until resolved + 90 d (TTL). A MESSAGE report's target id is <conversation id>:<message id>, and the conversation id is a hash of both participants' uids; like every report's document id it can confirm a guessed reporter uid after PurgeReporter (founder-accepted 2026-10-29, ADR-0016 note 2026-10-28)"},
}

// allowed reports whether a hit for the deleted uid in collection/field is on the Q10 allowlist.
func allowed(collection, field string) bool {
	return slices.ContainsFunc(residueAllowlist, func(a residueAllowance) bool {
		return a.Collection == collection && (a.Field == "" || a.Field == field)
	})
}

var collectionNameConst = regexp.MustCompile(`(?i)collection$`)

// collectionRef is a collection name found in non-test source.
type collectionRef struct {
	Name, Where string
}

// scanCollectionNames parses the non-test sources under roots and returns every collection the code names: string
// constants/vars whose identifier ends in "collection" (case-insensitive, so Subcollection too) and literal
// arguments of .Collection(...) / .CollectionGroup(...) calls.
func scanCollectionNames(t *testing.T, roots ...string) []collectionRef {
	t.Helper()
	var out []collectionRef
	fset := token.NewFileSet()
	for _, root := range roots {
		err := filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
			if err != nil {
				return err
			}
			if d.IsDir() {
				if d.Name() == "gen" || d.Name() == "testdata" {
					return filepath.SkipDir
				}
				return nil
			}
			if !strings.HasSuffix(path, ".go") || strings.HasSuffix(path, "_test.go") {
				return nil
			}
			f, perr := parser.ParseFile(fset, path, nil, 0)
			if perr != nil {
				return perr
			}
			ast.Inspect(f, func(n ast.Node) bool {
				switch n := n.(type) {
				case *ast.ValueSpec:
					for i, id := range n.Names {
						if i >= len(n.Values) || !collectionNameConst.MatchString(id.Name) {
							continue
						}
						if lit, ok := n.Values[i].(*ast.BasicLit); ok && lit.Kind == token.STRING {
							s, _ := strconv.Unquote(lit.Value)
							out = append(out, collectionRef{s, id.Name + " at " + fset.Position(id.Pos()).String()})
						}
					}
				case *ast.CallExpr:
					sel, ok := n.Fun.(*ast.SelectorExpr)
					if !ok || (sel.Sel.Name != "Collection" && sel.Sel.Name != "CollectionGroup") || len(n.Args) == 0 {
						return true
					}
					if lit, ok := n.Args[0].(*ast.BasicLit); ok && lit.Kind == token.STRING {
						s, _ := strconv.Unquote(lit.Value)
						out = append(out, collectionRef{s, sel.Sel.Name + "(" + lit.Value + ") at " + fset.Position(n.Pos()).String()})
					}
				}
				return true
			})
			return nil
		})
		if err != nil {
			t.Fatalf("scan %s: %v", root, err)
		}
	}
	return out
}

func rowFor(name string) (collectionRow, bool) {
	for _, r := range lifecycleCollections {
		if r.Name == name {
			return r, true
		}
	}
	return collectionRow{}, false
}

// readOnlyToday lists pendingEraser collections the code already names but never writes (so there is nothing to erase
// yet). Adding to it needs the same review as an allowlist entry.
var readOnlyToday = map[string]bool{}

// coverageProblems checks refs and the table against the registered step and section names. It is a function so the
// mutation tests below can prove the guard fails on each kind of gap.
func coverageProblems(refs []collectionRef, rows []collectionRow, steps, sections []string) []string {
	var problems []string
	byName := map[string]collectionRow{}
	for _, r := range rows {
		byName[r.Name] = r
	}
	for _, ref := range refs {
		row, ok := byName[ref.Name]
		if !ok {
			problems = append(problems, "collection "+strconv.Quote(ref.Name)+" ("+ref.Where+") has no row in lifecycleCollections: register an Eraser (or a Q10 allowlist entry) and add the row")
			continue
		}
		if row.Disposition == pendingEraser && !readOnlyToday[row.Name] {
			problems = append(problems, "collection "+strconv.Quote(ref.Name)+" ("+ref.Where+") is now named in code but its row is still pendingEraser: register the Eraser and update the row")
		}
	}
	for _, r := range rows {
		if r.Cite == "" || r.Owner == "" {
			problems = append(problems, "row "+strconv.Quote(r.Name)+" has no Owner/Cite")
		}
		switch r.Disposition {
		case erasedByStep:
			if r.Step != "identity" && !slices.Contains(steps, r.Step) {
				problems = append(problems, "row "+strconv.Quote(r.Name)+": step "+strconv.Quote(r.Step)+" is not registered (steps: "+strings.Join(steps, ",")+")")
			}
			if r.Section != "" && r.Section != "profile" && r.Section != "account" && !slices.Contains(sections, r.Section) {
				problems = append(problems, "row "+strconv.Quote(r.Name)+": export section "+strconv.Quote(r.Section)+" is not registered")
			}
			if r.Section == "" && r.ExportNote == "" {
				problems = append(problems, "row "+strconv.Quote(r.Name)+": neither an export section nor an ExportNote")
			}
		case pendingEraser, notPersonal:
		default:
			problems = append(problems, "row "+strconv.Quote(r.Name)+" has no disposition")
		}
	}
	sort.Strings(problems)
	return problems
}

func registeredLifecycle(t *testing.T) (steps, sections []string) {
	t.Helper()
	l, err := identity.NewLifecycle(identity.LifecycleDeps{
		Repo: stubRepo{}, Cache: identity.NewCache(time.Minute), Publisher: stubPub{}, Auth: stubAuth{},
		ExportRetention: time.Hour, ExportURLTTL: time.Minute,
	})
	if err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterLifecycleModules(l, posts.NewFirestoreRepo(nil), graph.NewFirestoreRepo(nil), media.NewPurger(nil, nil, ""), notifications.NewFirestoreRepo(nil)); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterEngagementLifecycle(l, engagement.NewFirestoreRepo(nil, engagement.WriteDeps{})); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterArticleLifecycle(l, nil); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterModerationLifecycle(l, moderation.NewFirestoreRepo(nil, nil), nil); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterScheduledLifecycle(l, posts.NewFirestoreRepo(nil)); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterBookmarkLifecycle(l, engagement.NewFirestoreRepo(nil, engagement.WriteDeps{})); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterFollowRequestsLifecycle(l, graph.NewFirestoreRepo(nil)); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterMessagingLifecycle(l, messaging.NewFirestoreRepo(nil, nil), nopHandles{}, nopSocial{}, nil, nil); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterListsLifecycle(l, lists.NewFirestoreRepo(nil, nil, nil), nil, nil, nil); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterPollVoteLifecycle(l, engagement.NewFirestoreRepo(nil, engagement.WriteDeps{}), 720*time.Hour); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterCommunitiesLifecycle(l, communities.NewFirestoreRepo(nil, nil), nil); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterBeaconsLifecycle(l, beacons.NewFirestoreRepo(nil, nil, nil), nil, 0); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterOutboxLifecycle(l, outbox.New(nil, outbox.Config{})); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterBillingLifecycle(l, billing.NewFirestoreBindings(nil), billing.NewCustomerEraser(billing.NewFirestoreBindings(nil), nil)); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterImpressionLifecycle(l, engagement.NewFirestoreRepo(nil, engagement.WriteDeps{})); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterDailyStatsLifecycle(l, identity.NewDailyStatsRepo(nil, nil)); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterLocationLifecycle(l, location.NewFirestoreRepo(nil, nil), nil); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterKeysLifecycle(l, keys.NewFirestoreRepo(nil)); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterExploreHiddenLifecycle(l, search.NewHiddenLifecycleStore(nil)); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterRankingsLifecycle(l, rankings.NewFirestoreRepo(nil)); err != nil {
		t.Fatal(err)
	}
	if err := apilifecycle.RegisterStoriesLifecycle(l, stories.NewLifecycle(nil)); err != nil {
		t.Fatal(err)
	}
	return l.StepNames(), l.ExportSectionNames()
}

// TestLifecycleCollections_EveryCollectionHasARow is the gate: it fails `make ci` naming any collection constant
// or Collection("...") literal in backend/internal or backend/pkg/platform that has no row, any row whose Eraser or
// export section is not registered, and any pendingEraser row whose collection the code started writing.
func TestLifecycleCollections_EveryCollectionHasARow(t *testing.T) {
	refs := scanCollectionNames(t, "..", "../../pkg/platform")
	if len(refs) < 8 {
		t.Fatalf("the scan found only %d collection names (%v): the scanner or the layout changed", len(refs), refs)
	}
	steps, sections := registeredLifecycle(t)
	if problems := coverageProblems(refs, lifecycleCollections, steps, sections); len(problems) > 0 {
		t.Fatalf("collection coverage:\n  %s", strings.Join(problems, "\n  "))
	}
	got := map[string]bool{}
	for _, r := range refs {
		got[r.Name] = true
	}
	for _, want := range []string{"users", "handles", "exports", "private", "quotas", "idempotency", "graph", "follows", "posts"} {
		if !got[want] {
			t.Errorf("the scan did not find %q: the scanner missed a naming pattern", want)
		}
	}
}

// TestLifecycleCollections_GuardCatchesGaps proves the guard itself: each kind of gap produces a failure that names
// the collection.
func TestLifecycleCollections_GuardCatchesGaps(t *testing.T) {
	steps, sections := registeredLifecycle(t)
	real := scanCollectionNames(t, "..", "../../pkg/platform")
	tests := []struct {
		name string
		refs []collectionRef
		rows []collectionRow
		want string
	}{
		{"new collection constant without a row", append(slices.Clone(real), collectionRef{"pinboards", "pinboardsCollection at x.go:1"}), lifecycleCollections, `"pinboards"`},
		{"row names an unregistered step", nil, append(slices.Clone(lifecycleCollections), collectionRow{Name: "likes2", Disposition: erasedByStep, Step: "engagement2", ExportNote: "n", Owner: "o", Cite: "c"}), `step "engagement2" is not registered`},
		{"row names an unregistered section", nil, append(slices.Clone(lifecycleCollections), collectionRow{Name: "x", Disposition: erasedByStep, Step: "graph", Section: "likes", Owner: "o", Cite: "c"}), `export section "likes" is not registered`},
		{"pending row for a collection the code writes", []collectionRef{{"pendingthing", "pendingthingCollection at m.go:1"}}, append(slices.Clone(lifecycleCollections), collectionRow{Name: "pendingthing", Disposition: pendingEraser, Owner: "o", Cite: "ADR-0025 D11"}), `still pendingEraser`},
		{"row without a citation", nil, []collectionRow{{Name: "x", Disposition: notPersonal, Owner: "o"}}, `no Owner/Cite`},
		{"row without a disposition", nil, []collectionRow{{Name: "x", Owner: "o", Cite: "c"}}, `no disposition`},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			problems := strings.Join(coverageProblems(tt.refs, tt.rows, steps, sections), "\n")
			if !strings.Contains(problems, tt.want) {
				t.Errorf("problems = %q, want one containing %q", problems, tt.want)
			}
		})
	}
	// The followRequests row is only green while the follow_requests step and section are registered.
	without := func(in []string, name string) []string {
		return slices.DeleteFunc(slices.Clone(in), func(s string) bool { return s == name })
	}
	if p := strings.Join(coverageProblems(nil, lifecycleCollections, without(steps, "follow_requests"), sections), "\n"); !strings.Contains(p, `step "follow_requests" is not registered`) {
		t.Errorf("dropping the follow_requests step went unnoticed: %q", p)
	}
	if p := strings.Join(coverageProblems(nil, lifecycleCollections, steps, without(sections, "follow_requests")), "\n"); !strings.Contains(p, `export section "follow_requests" is not registered`) {
		t.Errorf("dropping the follow_requests section went unnoticed: %q", p)
	}
	// The four messaging rows are only green while the messaging step and the messages section are registered ...
	if p := strings.Join(coverageProblems(nil, lifecycleCollections, without(steps, "messaging"), sections), "\n"); !strings.Contains(p, `step "messaging" is not registered`) {
		t.Errorf("dropping the messaging step went unnoticed: %q", p)
	}
	if p := strings.Join(coverageProblems(nil, lifecycleCollections, steps, without(sections, "messages")), "\n"); !strings.Contains(p, `export section "messages" is not registered`) {
		t.Errorf("dropping the messages section went unnoticed: %q", p)
	}
	// The lists row is only green while the lists step and the lists section are registered, and the guard names the collection
	// when the row is removed.
	if p := strings.Join(coverageProblems(nil, lifecycleCollections, without(steps, "lists"), sections), "\n"); !strings.Contains(p, `step "lists" is not registered`) {
		t.Errorf("dropping the lists step went unnoticed: %q", p)
	}
	if p := strings.Join(coverageProblems(nil, lifecycleCollections, steps, without(sections, "lists")), "\n"); !strings.Contains(p, `export section "lists" is not registered`) {
		t.Errorf("dropping the lists section went unnoticed: %q", p)
	}
	// The three communities rows are only green while the communities step and section are registered, and the guard names
	// each collection when its row is removed.
	if p := strings.Join(coverageProblems(nil, lifecycleCollections, without(steps, "communities"), sections), "\n"); !strings.Contains(p, `step "communities" is not registered`) {
		t.Errorf("dropping the communities step went unnoticed: %q", p)
	}
	if p := strings.Join(coverageProblems(nil, lifecycleCollections, steps, without(sections, "communities")), "\n"); !strings.Contains(p, `export section "communities" is not registered`) {
		t.Errorf("dropping the communities section went unnoticed: %q", p)
	}
	for _, name := range []string{"communities", "communityMembers", "communityMemberships"} {
		t.Run("without the "+name+" row", func(t *testing.T) {
			rows := slices.DeleteFunc(slices.Clone(lifecycleCollections), func(r collectionRow) bool { return r.Name == name })
			if len(rows) != len(lifecycleCollections)-1 {
				t.Fatalf("the table has no %q row to remove", name)
			}
			if p := strings.Join(coverageProblems(real, rows, steps, sections), "\n"); !strings.Contains(p, `collection "`+name+`"`) || !strings.Contains(p, "has no row in lifecycleCollections") {
				t.Errorf("removing the %s row went unnoticed: %q", name, p)
			}
			found := false
			for _, r := range real {
				found = found || r.Name == name
			}
			if !found {
				t.Errorf("the scan did not find the %s collection in internal/communities", name)
			}
		})
	}
	// The two key directory rows are only green while the keys step and section are registered, and the guard names each
	// collection when its row is removed.
	if p := strings.Join(coverageProblems(nil, lifecycleCollections, without(steps, "keys"), sections), "\n"); !strings.Contains(p, `step "keys" is not registered`) {
		t.Errorf("dropping the keys step went unnoticed: %q", p)
	}
	if p := strings.Join(coverageProblems(nil, lifecycleCollections, steps, without(sections, "keys")), "\n"); !strings.Contains(p, `export section "keys" is not registered`) {
		t.Errorf("dropping the keys section went unnoticed: %q", p)
	}
	for _, name := range []string{"keyDevices", "keyPackages"} {
		t.Run("without the "+name+" row", func(t *testing.T) {
			rows := slices.DeleteFunc(slices.Clone(lifecycleCollections), func(r collectionRow) bool { return r.Name == name })
			if len(rows) != len(lifecycleCollections)-1 {
				t.Fatalf("the table has no %q row to remove", name)
			}
			if p := strings.Join(coverageProblems(real, rows, steps, sections), "\n"); !strings.Contains(p, `collection "`+name+`"`) || !strings.Contains(p, "has no row in lifecycleCollections") {
				t.Errorf("removing the %s row went unnoticed: %q", name, p)
			}
		})
	}
	// The public id lookup (identity's publicIdsCollection) is found by the scan and needs its row.
	t.Run("without the publicIds row", func(t *testing.T) {
		rows := slices.DeleteFunc(slices.Clone(lifecycleCollections), func(r collectionRow) bool { return r.Name == "publicIds" })
		if len(rows) != len(lifecycleCollections)-1 {
			t.Fatal("the table has no publicIds row to remove")
		}
		if p := strings.Join(coverageProblems(real, rows, steps, sections), "\n"); !strings.Contains(p, `collection "publicIds"`) || !strings.Contains(p, "has no row in lifecycleCollections") {
			t.Errorf("removing the publicIds row went unnoticed: %q", p)
		}
	})
	t.Run("without the lists row", func(t *testing.T) {
		rows := slices.DeleteFunc(slices.Clone(lifecycleCollections), func(r collectionRow) bool { return r.Name == "lists" })
		if len(rows) != len(lifecycleCollections)-1 {
			t.Fatal("the table has no lists row to remove")
		}
		if p := strings.Join(coverageProblems(real, rows, steps, sections), "\n"); !strings.Contains(p, `collection "lists"`) || !strings.Contains(p, "has no row in lifecycleCollections") {
			t.Errorf("removing the lists row went unnoticed: %q", p)
		}
		found := false
		for _, r := range real {
			found = found || r.Name == "lists"
		}
		if !found {
			t.Error("the scan did not find the lists collection in internal/lists")
		}
	})
	// ... and the guard fails, naming the collection, when any one of the six rows is removed (the two E2EE ones included).
	for _, name := range []string{"conversations", "messages", "dmInbox", "dmRequests", "commits", "dmWelcomes"} {
		t.Run("without the "+name+" row", func(t *testing.T) {
			rows := slices.DeleteFunc(slices.Clone(lifecycleCollections), func(r collectionRow) bool { return r.Name == name })
			if len(rows) != len(lifecycleCollections)-1 {
				t.Fatalf("the table has no %q row to remove", name)
			}
			if p := strings.Join(coverageProblems(real, rows, steps, sections), "\n"); !strings.Contains(p, `collection "`+name+`"`) || !strings.Contains(p, "has no row in lifecycleCollections") {
				t.Errorf("removing the %s row went unnoticed: %q", name, p)
			}
		})
	}
	// The scan sees all six collections in messaging's sources (the rows above are what it must be matched against).
	seen := map[string]bool{}
	for _, r := range real {
		seen[r.Name] = true
	}
	for _, name := range []string{"conversations", "messages", "dmInbox", "dmRequests", "commits", "dmWelcomes"} {
		if !seen[name] {
			t.Errorf("the scan did not find the %q collection in internal/messaging", name)
		}
	}
	if problems := coverageProblems(nil, lifecycleCollections, steps, sections); len(problems) != 0 {
		t.Errorf("the shipped table has problems on its own: %v", problems)
	}
}

// TestLifecycleCollections_AllowlistIsCited: every residue allowance and row carries a citation, and the
// allowlist is exactly the reviewed set (a growth of it is a reviewed change, not a drive-by).
func TestLifecycleCollections_AllowlistIsCited(t *testing.T) {
	cite := regexp.MustCompile(`ADR-\d{4}|runbook`)
	for _, a := range residueAllowlist {
		if !cite.MatchString(a.Cite) {
			t.Errorf("allowlist entry %s.%s cites no ADR/runbook: %q", a.Collection, a.Field, a.Cite)
		}
	}
	for _, r := range lifecycleCollections {
		if !cite.MatchString(r.Cite) {
			t.Errorf("row %q cites no ADR: %q", r.Name, r.Cite)
		}
	}
	steps, _ := registeredLifecycle(t)
	for _, g := range lifecycleGCSPrefixes {
		if !cite.MatchString(g.Cite) {
			t.Errorf("GCS row %s/%s cites no ADR: %q", g.Bucket, g.Prefix, g.Cite)
		}
		if g.Disposition == erasedByStep && g.Step != "identity" && !slices.Contains(steps, g.Step) {
			t.Errorf("GCS row %s/%s: step %q is not registered", g.Bucket, g.Prefix, g.Step)
		}
	}
	// The allowlist matcher the emulator sweep uses: Q10 entries match, everything else does not.
	for _, tt := range []struct {
		collection, field string
		want              bool
	}{
		{"idempotency", "uid", true}, {"graph", "blocked", true}, {"graph", "muted", true}, {"posts", "mentionIds", true},
		{"graph", "blockedBy", false}, {"graph", "following", false}, {"posts", "authorId", false}, {"follows", "followerId", false},
		{"exports", "uid", false}, {"handles", "uid", false}, {"users", "__name__", false}, {"pinboards", "uid", false},
	} {
		if got := allowed(tt.collection, tt.field); got != tt.want {
			t.Errorf("allowed(%q, %q) = %v, want %v", tt.collection, tt.field, got, tt.want)
		}
	}
	if row, ok := rowFor("exports"); !ok || row.Step != "identity" {
		t.Errorf("rowFor(exports) = %+v, %v", row, ok)
	}
	if _, ok := rowFor("pinboards"); ok {
		t.Error("rowFor(pinboards) found a row")
	}
	// 5 + 2 reports entries (reports about the account are kept until resolved + 90 d).
	if got, want := len(residueAllowlist), 7; got != want {
		t.Errorf("residue allowlist has %d entries, want %d: a new entry needs an ADR amendment and a privacy-policy update (Q10)", got, want)
	}
}

// stubRepo, stubPub and stubAuth are inert collaborators for identity.NewLifecycle, which only needs them to be non-nil.
type (
	stubRepo struct{ identity.LifecycleRepo }
	stubPub  struct{ identity.JobPublisher }
	stubAuth struct{ identity.AuthClient }
)

// nopHandles and nopSocial satisfy the messaging lifecycle's lookups; the guard registers the step but never runs it.
type nopHandles struct{}

func (nopHandles) GetProfiles(context.Context, []string) (map[string]identity.Profile, error) {
	return nil, nil
}

type nopSocial struct{}

func (nopSocial) Snapshot(context.Context, string) (graph.Snapshot, error) {
	return graph.Snapshot{}, nil
}
