package main

import (
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"math"
	"strings"
	"time"
)

// clampInt32 converts n to int32, saturating at the int32 bounds instead of wrapping.
func clampInt32(n int) int32 {
	if n > math.MaxInt32 {
		return math.MaxInt32
	}
	if n < math.MinInt32 {
		return math.MinInt32
	}
	return int32(n)
}

// EnvName identifies one of the three supported target environments.
type EnvName string

const (
	EnvEmulator EnvName = "emulator"
	EnvDev      EnvName = "dev"
	EnvProd     EnvName = "prod"
)

// EnvProfile configures how Seed Studio talks to a Dzeroth environment.
// AppCheckDebugToken is stored strictly in the OS keychain (never serialized to vault.json).
type EnvProfile struct {
	Name               EnvName `json:"name"`
	APIURL             string  `json:"apiUrl"`
	ProjectID          string  `json:"projectId"`
	WebAPIKey          string  `json:"webApiKey"`
	AppCheckAppID      string  `json:"appCheckAppId,omitempty"`
	AppCheckDebugToken string  `json:"-"`
	AuthEmulatorURL    string  `json:"authEmulatorUrl,omitempty"`
	ClientHeader       string  `json:"clientHeader"`
	PaceMillis         int     `json:"paceMillis"`
}

// VaultAccount holds local-only metadata and in-memory runtime state for one managed account.
// Passwords live strictly in the OS keychain (SecretStore) and ID tokens strictly in memory;
// neither field can be serialized into .seedstudio/vault.json.
type VaultAccount struct {
	AccountKey  string `json:"accountKey"`
	Email       string `json:"email"`
	Password    string `json:"-"`
	UID         string `json:"uid,omitempty"`
	PublicID    string `json:"publicId,omitempty"`
	Handle      string `json:"handle,omitempty"`
	DisplayName string `json:"displayName,omitempty"`
	Niche       string `json:"niche,omitempty"`
	Paused      bool   `json:"paused,omitempty"`
	// ProfilePending: Seed Studio created this account in Firebase and has not yet written its profile from the
	// sheet. A sync fills the profile of such an account; any other account's profile is the founder's, edited in the
	// app. Older vaults have no such field: their accounts read as filled.
	ProfilePending bool `json:"profilePending,omitempty"`
	// PasswordStored records that this account already has a password stored in the OS keychain (or migrated from
	// a legacy vault). If the keychain cannot be read or is missing the entry on another machine, sync refuses to
	// generate and push a replacement password onto the real Firebase account.
	PasswordStored bool      `json:"passwordStored,omitempty"`
	IDToken        string    `json:"-"`
	TokenExpiry    time.Time `json:"-"`
	LastSyncAt     time.Time `json:"lastSyncAt,omitempty"`
}

// VaultFile is the root structure of .seedstudio/vault.json.
type VaultFile struct {
	ActiveEnv           EnvName                             `json:"activeEnv"`
	Profiles            map[EnvName]EnvProfile              `json:"profiles"`
	Accounts            map[EnvName]map[string]VaultAccount `json:"accounts"`
	Communities         map[EnvName]map[string]string       `json:"communities"`                   // community_key -> community_id
	CommunitySyncHashes map[EnvName]map[string]string       `json:"communitySyncHashes,omitempty"` // community_key -> last synced row hash
	Lists               map[EnvName]map[string]string       `json:"lists"`                         // list_key -> list_id
	ListSyncHashes      map[EnvName]map[string]string       `json:"listSyncHashes,omitempty"`      // list_key -> last synced row hash
	Posts               map[EnvName]map[string]string       `json:"posts"`                         // row_id -> post_id
	ScheduledPosts      map[EnvName]map[string]string       `json:"scheduledPosts,omitempty"`      // row_id -> scheduled_id
	Articles            map[EnvName]map[string]string       `json:"articles"`                      // row_id -> article_id
	MediaRootDir        string                              `json:"mediaRootDir,omitempty"`
}

// AccountRow represents one row in the Excel "Accounts" sheet.
type AccountRow struct {
	RowNum      int    `json:"rowNum"`
	AccountKey  string `json:"accountKey"`
	Email       string `json:"email"`
	Handle      string `json:"handle"`
	DisplayName string `json:"displayName"`
	Bio         string `json:"bio"`
	Location    string `json:"location"`
	Website     string `json:"website"`
	AvatarFile  string `json:"avatarFile"`
	Niche       string `json:"niche"`
	Enabled     bool   `json:"enabled"`
	UID         string `json:"uid"`
	Status      string `json:"status"`
	LastError   string `json:"lastError"`
}

// CommunityRow represents one row in the Excel "Communities" sheet.
type CommunityRow struct {
	RowNum        int      `json:"rowNum"`
	CommunityKey  string   `json:"communityKey"`
	Name          string   `json:"name"`
	Description   string   `json:"description"`
	RulesRaw      string   `json:"rulesRaw"`
	AvatarFile    string   `json:"avatarFile"`
	Visibility    string   `json:"visibility"`
	OwnerKey      string   `json:"ownerKey"`
	ModeratorKeys []string `json:"moderatorKeys"`
	MemberKeys    []string `json:"memberKeys"`
	CommunityID   string   `json:"communityId"`
	Status        string   `json:"status"`
	LastError     string   `json:"lastError"`
}

// PostRow represents one row in the Excel "Posts" sheet.
type PostRow struct {
	RowNum           int        `json:"rowNum"`
	RowID            string     `json:"rowId"`
	AccountKey       string     `json:"accountKey"`
	CommunityKey     string     `json:"communityKey"`
	PostType         string     `json:"postType"` // text|media|video|gif|poll|reply|quote
	Text             string     `json:"text"`
	MediaFiles       []string   `json:"mediaFiles"`
	MediaIDs         []string   `json:"mediaIds,omitempty"` // already-uploaded media (Quick Composer); used instead of MediaFiles
	HasGIF           bool       `json:"hasGif,omitempty"`   // true when any attached media is a GIF (ineligible for native SchedulePost)
	MediaUploadedAt  *time.Time `json:"mediaUploadedAt,omitempty"`
	AltTexts         []string   `json:"altTexts"`
	PollChoices      []string   `json:"pollChoices"`
	PollDurationMins int32      `json:"pollDurationMins"`
	ParentRowID      string     `json:"parentRowId"`
	ScheduledAt      string     `json:"scheduledAt"`
	Mode             string     `json:"mode"` // now|auto_schedule|local_drip
	PostID           string     `json:"postId"`
	ScheduledID      string     `json:"scheduledId"`
	Status           string     `json:"status"`
	PublishedAt      string     `json:"publishedAt"`
	LastError        string     `json:"lastError"`
}

// ArticleRow represents one row in the Excel "Articles" sheet.
type ArticleRow struct {
	RowNum          int        `json:"rowNum"`
	RowID           string     `json:"rowId"`
	AccountKey      string     `json:"accountKey"`
	Title           string     `json:"title"`
	CoverFile       string     `json:"coverFile"`
	CoverMediaID    string     `json:"coverMediaId,omitempty"` // already-uploaded cover (Quick Composer); used instead of CoverFile
	CoverUploadedAt *time.Time `json:"coverUploadedAt,omitempty"`
	BodyMarkdown    string     `json:"bodyMarkdown"`
	Caption         string     `json:"caption"`
	ScheduledAt     string     `json:"scheduledAt"`
	ArticleID       string     `json:"articleId"`
	PostID          string     `json:"postId"`
	Status          string     `json:"status"`
	PublishedAt     string     `json:"publishedAt"`
	LastError       string     `json:"lastError"`
}

// ListRow represents one row in the Excel "Lists" sheet.
type ListRow struct {
	RowNum      int      `json:"rowNum"`
	ListKey     string   `json:"listKey"`
	OwnerKey    string   `json:"ownerKey"`
	Name        string   `json:"name"`
	Description string   `json:"description"`
	IsPrivate   bool     `json:"isPrivate"`
	MemberKeys  []string `json:"memberKeys"`
	ListID      string   `json:"listId"`
	Status      string   `json:"status"`
	LastError   string   `json:"lastError"`
}

// InteractionRow represents one row in the Excel "Interactions" sheet.
type InteractionRow struct {
	RowNum          int    `json:"rowNum"`
	RowID           string `json:"rowId"`
	ActorKey        string `json:"actorKey"`
	Action          string `json:"action"` // follow|like|repost|vote_poll|join_community
	TargetKeyOrID   string `json:"targetKeyOrId"`
	PollChoiceIndex int32  `json:"pollChoiceIndex"`
	DelayMins       int    `json:"delayMins"`
	Status          string `json:"status"`
	ExecutedAt      string `json:"executedAt"`
	LastError       string `json:"lastError"`
}

// Workbook holds all parsed sheets from an uploaded .xlsx file.
type Workbook struct {
	Accounts     []AccountRow     `json:"accounts"`
	Communities  []CommunityRow   `json:"communities"`
	Posts        []PostRow        `json:"posts"`
	Articles     []ArticleRow     `json:"articles"`
	Lists        []ListRow        `json:"lists"`
	Interactions []InteractionRow `json:"interactions"`
}

// ValidationIssue describes one pre-flight error or warning for an Excel row.
type ValidationIssue struct {
	Sheet    string `json:"sheet"`
	RowNum   int    `json:"rowNum"`
	Field    string `json:"field"`
	Severity string `json:"severity"` // "error" | "warning"
	Message  string `json:"message"`
}

// MediaOrphanAfter mirrors backend/internal/media.OrphanAfter (7 days): unattached pre-uploaded media is swept
// after 7 days if no post or article has referenced it yet.
const (
	MediaOrphanAfter      = 7 * 24 * time.Hour
	MediaExpiryWarnBefore = 24 * time.Hour
)

// QueueItem is a persisted item in the local drip queue (.seedstudio/queue.json).
type QueueItem struct {
	ID              string          `json:"id"`
	Env             EnvName         `json:"env"`
	Kind            string          `json:"kind"` // "post" | "article" | "interaction"
	AccountKey      string          `json:"accountKey"`
	SourceRowID     string          `json:"sourceRowId,omitempty"`
	Summary         string          `json:"summary"`
	DueAt           time.Time       `json:"dueAt"`
	Status          string          `json:"status"` // "pending" | "running" | "done" | "failed" | "cancelled"
	ResultID        string          `json:"resultId,omitempty"`
	LastError       string          `json:"lastError,omitempty"`
	Attempts        int             `json:"attempts"`
	CreatedAt       time.Time       `json:"createdAt"`
	ExecutedAt      *time.Time      `json:"executedAt,omitempty"`
	MediaUploadedAt *time.Time      `json:"mediaUploadedAt,omitempty"`
	PostPayload     *PostRow        `json:"postPayload,omitempty"`
	ArticleData     *ArticleRow     `json:"articleData,omitempty"`
	InteractData    *InteractionRow `json:"interactData,omitempty"`
}

// OverdueQueueItem reports one pending drip-queue item whose DueAt has passed, across any environment,
// along with the concrete reasons it has not executed yet.
type OverdueQueueItem struct {
	ID            string    `json:"id"`
	Env           EnvName   `json:"env"`
	Kind          string    `json:"kind"`
	AccountKey    string    `json:"accountKey"`
	Summary       string    `json:"summary"`
	DueAt         time.Time `json:"dueAt"`
	Reasons       []string  `json:"reasons"`
	OverdueReason string    `json:"overdueReason"`
}

// ExpiringMediaWarning reports a pending drip-queue item whose pre-uploaded media is close to or past
// the 7-day orphan sweep window (internal/media.OrphanAfter).
type ExpiringMediaWarning struct {
	ID              string    `json:"id"`
	Env             EnvName   `json:"env"`
	Kind            string    `json:"kind"`
	AccountKey      string    `json:"accountKey"`
	Summary         string    `json:"summary"`
	DueAt           time.Time `json:"dueAt"`
	MediaUploadedAt time.Time `json:"mediaUploadedAt"`
	MediaExpiresAt  time.Time `json:"mediaExpiresAt"`
	Expired         bool      `json:"expired"`
	HoursRemaining  float64   `json:"hoursRemaining"`
	Message         string    `json:"message"`
}

// QueueItemView decorates a persisted QueueItem with live overdue and pre-uploaded media expiry diagnostics.
type QueueItemView struct {
	QueueItem
	Overdue         bool       `json:"overdue,omitempty"`
	OverdueReasons  []string   `json:"overdueReasons,omitempty"`
	OverdueReason   string     `json:"overdueReason,omitempty"`
	MediaExpiresAt  *time.Time `json:"mediaExpiresAt,omitempty"`
	MediaExpiring   bool       `json:"mediaExpiring,omitempty"`
	MediaExpired    bool       `json:"mediaExpired,omitempty"`
	MediaExpiryNote string     `json:"mediaExpiryNote,omitempty"`
}

// DefaultMaxRows caps how many non-skipped rows a single SyncWorkbook run may process unless
// the operator explicitly raises the cap and types the new number as confirmation.
const DefaultMaxRows = 50

// SyncOptions selects which Excel tabs to sync in a run.
type SyncOptions struct {
	Accounts     bool `json:"accounts"`
	Communities  bool `json:"communities"`
	Lists        bool `json:"lists"`
	Posts        bool `json:"posts"`
	Articles     bool `json:"articles"`
	Interactions bool `json:"interactions"`
	// OverwriteProfiles lets an Accounts sync replace the bio, location, website and avatar of accounts that already
	// exist. Off by default: those accounts are used daily in the app, and a sync must not undo edits made there.
	OverwriteProfiles bool   `json:"overwriteProfiles,omitempty"`
	MediaRootDir      string `json:"mediaRootDir,omitempty"`
	DryRun            bool   `json:"dryRun,omitempty"`
	// MaxRows caps non-skipped rows processed in one run (defaults to DefaultMaxRows = 50).
	// Raising it above DefaultMaxRows requires typing the new cap in MaxRowsConfirm.
	MaxRows        int    `json:"maxRows,omitempty"`
	MaxRowsConfirm string `json:"maxRowsConfirm,omitempty"`
	// PlanToken is the single-use confirmation token issued by POST /api/excel/sync/plan and required for real prod syncs.
	PlanToken string `json:"planToken,omitempty"`
}

// SyncPlanCounts summarizes how many rows each tab would sync on the next run.
type SyncPlanCounts struct {
	Accounts     int `json:"accounts"`
	Communities  int `json:"communities"`
	Lists        int `json:"lists"`
	Posts        int `json:"posts"`
	Articles     int `json:"articles"`
	Interactions int `json:"interactions"`
	Skipped      int `json:"skipped"`
	TotalRows    int `json:"totalRows"`
}

// SyncPlan is the dry-run summary returned by POST /api/excel/sync/plan before confirming a real prod sync.
type SyncPlan struct {
	Token             string         `json:"token"`
	Env               EnvName        `json:"env"`
	ProjectID         string         `json:"projectId"`
	Counts            SyncPlanCounts `json:"counts"`
	MaxRows           int            `json:"maxRows"`
	DefaultMaxRows    int            `json:"defaultMaxRows"`
	WillHitCap        bool           `json:"willHitCap"`
	PlannedRows       int            `json:"plannedRows"`
	EstimatedAPICalls int            `json:"estimatedApiCalls"`
}

// SyncEvent is streamed to the dashboard during a sync run.
type SyncEvent struct {
	Timestamp string `json:"timestamp"`
	Sheet     string `json:"sheet"`
	Key       string `json:"key"`
	Status    string `json:"status"` // "info" | "ok" | "queued" | "skipped" | "error"
	Message   string `json:"message"`
}

// deterministicIdempotencyKey produces a valid Dzeroth idempotency_key (16-64 chars of [A-Za-z0-9_-]).
func deterministicIdempotencyKey(env EnvName, scope, id string) string {
	sum := sha256.Sum256([]byte(fmt.Sprintf("seedstudio|%s|%s|%s", env, scope, strings.TrimSpace(id))))
	return "ss_" + hex.EncodeToString(sum[:16])
}

// deterministicArticleID produces a valid client-generated Article.ArticleId (36 chars of [A-Za-z0-9_-],
// matching backend/internal/articles's ^[A-Za-z0-9_-]{16,64}$ rule).
func deterministicArticleID(env EnvName, rowID string) string {
	sum := sha256.Sum256([]byte(fmt.Sprintf("seedstudio|article_id|%s|%s", env, strings.TrimSpace(rowID))))
	return "art_" + hex.EncodeToString(sum[:16])
}
