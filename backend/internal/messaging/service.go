package messaging

import (
	"context"
	"errors"
	"log/slog"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// flagClass says whom FEATURE_MESSAGING must be on for.
type flagClass int

const (
	// perCaller needs the flag on for this caller: SendMessage and AcceptMessageRequest, which create new state.
	perCaller flagClass = iota
	// notGloballyOff only needs the flag not switched off for everyone: the reads and the clean-up RPCs, so a user dropped
	// from the allowlist or percent bucket can still read, clean up and report.
	notGloballyOff
)

// Limits are the messaging numbers the service enforces itself. Every value is config (the cost-caps-are-code rule), none a literal.
type Limits struct {
	// RequestMaxUnanswered is MESSAGES_REQUEST_MAX_UNANSWERED: messages a requester may send before the recipient answers.
	RequestMaxUnanswered int64
	// DMNewPerDay and NewAccountDMNewPerDay are QUOTA_DM_NEW_CONVERSATIONS_PER_DAY (20) and the new-account tier (5).
	DMNewPerDay, NewAccountDMNewPerDay int64
	// NewAccountSendsPerDay is MESSAGES_NEW_ACCOUNT_SENDS_PER_DAY (50): the SendMessage call cap of a new account. The
	// interceptor's DailyCap holds one number per procedure (MESSAGES_SENDS_PER_DAY, 300), so this tier is applied here.
	NewAccountSendsPerDay int64
	// NewAccountWindow is how long an account counts as new (QUOTA_NEW_ACCOUNT_WINDOW).
	NewAccountWindow time.Duration
	// ConversationCacheEntries is CACHE_MESSAGING_CONVERSATION_ENTRIES.
	ConversationCacheEntries int
	// ResetsPerDay is MESSAGES_RESETS_PER_DAY (10): the daily cap "messages_resets_daily" on CommitConversation calls with
	// reset = true. The interceptor holds the per-call cap "messages_commits_daily" but cannot see the reset field, so the
	// service draws on this one (commitCaps). 0 = no reset cap (unit rigs).
	ResetsPerDay int64
	// CommitsPerConversationPerDay is MESSAGES_COMMITS_PER_CONVERSATION_PER_DAY (20): the daily cap
	// "messages_commits_per_conversation_daily" on CommitConversation calls per (caller, conversation id), a reset included.
	// It bounds what one caller can store against one conversation (and the peer's devices must download) in a day, whatever
	// the conversation's state; the interceptor cannot see the conversation id, so the service draws on it (commitCaps).
	// 0 = no per-conversation cap (unit rigs).
	CommitsPerConversationPerDay int64
}

// Deps are the collaborators of the service. Repo, Social and Profiles are required for ListConversations and SendMessage; Events and Badge may
// be nil (no push, no badge cache yet).
type Deps struct {
	Repo Repo
	// Groups stores plaintext group chats (groups_repo.go); nil makes every group RPC an internal error.
	Groups GroupRepo
	// GroupReadPositions is GROUP_READ_POSITIONS: a read is noted in the reader's own document (groups_read_marks.go).
	GroupReadPositions bool
	Social             Social
	// TxSocial reads the recipient's graph inside the send transaction and TxProfiles the recipient's users doc inside the
	// transaction of a send that creates a conversation; both are required for SendMessage.
	TxSocial   TxSocial
	TxProfiles identity.TxProfiles
	Profiles   Profiles
	Events     Events
	Badge      BadgeCache
	Limits     Limits
	// PostShare, Cards and Shares serve a shared post (post_share.go). PostShare is required for a send with
	// shared_post_id (without it such a send is an internal error); Cards nil renders every card unavailable; Shares nil
	// records no share.
	PostShare PostShareCheck
	Cards     PostCards
	Shares    ShareRecorder
	// Suggestions wires ListMessageSuggestions (F30); without Follows that RPC is an internal error for an enabled caller.
	Suggestions SuggestionDeps
	// Plans says whether someone is in a plan, for the plan of a group; nil makes setting one an internal error.
	Plans LivePlans
	// Devices answers the welcome-device check of an mls_init (the key directory); required for a send carrying mls_init
	// (without it such a send is an internal error), unused otherwise.
	Devices Devices
	// SessionCuts is identity's cached session cut: CommitConversation's two service caps are keyed by it as well, so a
	// session after a cut starts fresh (caps_after_cut.go). Nil = no cut (unit rigs).
	SessionCuts SessionCutReader
	// SharedCaps, when set (RATE_LIMIT_SHARED_DAILY_CAPS), also counts the new-account tier of the SendMessage cap across
	// every instance. Nil keeps it in memory.
	SharedCaps ratelimit.SharedCounter
	// AllowAnonymous is config.AuthEmulator only: the verified-email gate of Send and Accept lets emulator callers through.
	AllowAnonymous bool
	// CursorKey seals the list tokens (CURSOR_HMAC_KEY, like every other module); required for ListConversations.
	CursorKey []byte
	// RealtimeEnabled is config.RealtimeWS: CreateRealtimeTicket answers FEATURE_DISABLED (feature=realtime_ws) while false,
	// since /ws/messaging is then not served.
	RealtimeEnabled bool
	// TokenTTL is the lifetime of a persisted since or page token (RefreshTokenTTL, 30 days, when zero).
	TokenTTL time.Duration
	// ChatMedia signs the chat-media bucket's URLs (chat_media.go); nil makes those RPCs an internal error.
	ChatMedia ChatMediaStore
	// Archives keeps the offers of message archives (archives.go); nil makes those RPCs an internal error.
	Archives ArchiveRepo
	// Now is the clock (tests); nil is time.Now.
	Now func() time.Time
	Log *slog.Logger
}

// convCacheTTL is the staleness bound of the per-instance conversation cache: membership is immutable in
// a 1:1 conversation, state and clearedAt converge on other instances within 60 s. SendMessage never trusts the cached
// state: it re-reads the document in its transaction.
const convCacheTTL = 60 * time.Second

type service struct {
	flags FlagChecker
	d     Deps
	// convs caches conversations/{id} for the participant check of a send by conversation_id (convCacheTTL).
	convs *cache.LRU[string, ConvDoc]
	// newSends is the new-account tier of the SendMessage daily call cap (Limits.NewAccountSendsPerDay), in memory per
	// instance, and shared across instances when Deps.SharedCaps is set.
	newSends *ratelimit.DailyCap
	// resets is the CommitConversation reset cap (Limits.ResetsPerDay), in memory per instance; nil = none.
	resets *ratelimit.DailyCap
	// convCommits is the CommitConversation per-(caller, conversation) cap (Limits.CommitsPerConversationPerDay), in memory
	// per instance, keyed by convCommitKey; nil = none.
	convCommits *ratelimit.DailyCap
	// chatFiles is the daily volume of large chat files per caller (ChatFileMiBPerDay), in memory per instance.
	chatFiles *ratelimit.DailyCap
}

// New builds the Service: the flag gate, then the rules of every messaging RPC (the Service interface in api.go).
func New(fc FlagChecker, d Deps) Service {
	if d.Now == nil {
		d.Now = time.Now
	}
	if d.Log == nil {
		d.Log = slog.Default()
	}
	entries := d.Limits.ConversationCacheEntries
	if entries <= 0 {
		entries = 5000
	}
	s := &service{flags: fc, d: d, convs: cache.New[string, ConvDoc](entries, convCacheTTL)}
	if d.Limits.NewAccountSendsPerDay > 0 {
		s.newSends = ratelimit.NewDailyCap(d.Limits.NewAccountSendsPerDay).WithClock(d.Now).WithShared(d.SharedCaps, limitMessagesDaily+"_new_account")
	}
	if d.Limits.ResetsPerDay > 0 {
		s.resets = ratelimit.NewDailyCap(d.Limits.ResetsPerDay).WithClock(d.Now)
	}
	if d.Limits.CommitsPerConversationPerDay > 0 {
		s.convCommits = ratelimit.NewDailyCap(d.Limits.CommitsPerConversationPerDay).WithClock(d.Now)
	}
	s.chatFiles = ratelimit.NewDailyCap(ChatFileMiBPerDay).WithClock(d.Now)
	return s
}

// guard is the flag gate of every method, run before any Firestore access. Disabled is FAILED_PRECONDITION +
// FEATURE_DISABLED with metadata feature=messaging, before any read. A nil checker is off for everyone.
func (s *service) guard(ctx context.Context, uid string, class flagClass) error {
	return s.guardClassFlag(ctx, uid, class, FlagName)
}

// guardClassFlag is guard for another flag name (FEATURE_GROUPS after FEATURE_MESSAGING): the same classes and answer, with
// metadata feature = name.
func (s *service) guardClassFlag(ctx context.Context, uid string, class flagClass, name string) error {
	enabled := func(uid, name string) bool {
		if s.flags == nil {
			return false
		}
		if class == notGloballyOff {
			return !s.flags.GloballyOff(name)
		}
		return s.flags.Enabled(uid, name)
	}
	err := flags.Guard(ctx, enabled, uid, name)
	if err == nil {
		return nil
	}
	logger.SetRequestField(ctx, "feature", name)
	var ae *apierr.Error
	if errors.As(err, &ae) {
		return ae.WithMeta("feature", name)
	}
	return err
}
