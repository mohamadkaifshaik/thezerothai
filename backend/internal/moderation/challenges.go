package moderation

import (
	"fmt"
	"net"
	"net/url"
	"slices"
	"strings"
	"time"

	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"google.golang.org/protobuf/types/known/timestamppb"
)

// ContentChallengesFlagName is the wire name of FEATURE_CONTENT_CHALLENGES.
const ContentChallengesFlagName = "content_challenges"

const (
	challengesCollection  = "challenges"
	reviewersCollection   = "reviewers"
	modLogSubcollection   = "modLog"
	votesSubcollection    = "votes"
	maxEvidenceLinks      = 3
	maxEvidenceLinkBytes  = 2048
	maxSampledReviewers   = 5
	peerValidationQuorum  = 3
	challengesPerDayLimit = 2
)

type ChallengeStatus string

const (
	ChallengeStatusOpen      ChallengeStatus = "OPEN"
	ChallengeStatusUpheld    ChallengeStatus = "UPHELD"
	ChallengeStatusRejected  ChallengeStatus = "REJECTED"
	ChallengeStatusWithdrawn ChallengeStatus = "WITHDRAWN"
)

type ChallengeStage string

const (
	ChallengeStageAuthorResponse ChallengeStage = "AUTHOR_RESPONSE"
	ChallengeStagePeerValidation ChallengeStage = "PEER_VALIDATION"
	ChallengeStageOperatorReview ChallengeStage = "OPERATOR_REVIEW"
	ChallengeStageClosed         ChallengeStage = "CLOSED"
)

type ChallengeVoteValue string

const (
	ChallengeVoteUphold ChallengeVoteValue = "UPHOLD"
	ChallengeVoteReject ChallengeVoteValue = "REJECT"
)

type ModLogKind string

const (
	ModLogKindLabelSet          ModLogKind = "LABEL_SET"
	ModLogKindChallengeOpened   ModLogKind = "CHALLENGE_OPENED"
	ModLogKindChallengeResolved ModLogKind = "CHALLENGE_RESOLVED"
	ModLogKindLockdown          ModLogKind = "LOCKDOWN"
	ModLogKindTakedown          ModLogKind = "TAKEDOWN"
	ModLogKindRestored          ModLogKind = "RESTORED"
	ModLogKindAuthorReplied     ModLogKind = "AUTHOR_REPLIED"
)

// ModLogDecider is who settled a challenge: a role, never a person.
type ModLogDecider string

const (
	ModLogByAuthor    ModLogDecider = "AUTHOR"
	ModLogByReaders   ModLogDecider = "READERS"
	ModLogByModerator ModLogDecider = "MODERATOR"
)

// Challenge is the domain model of challenges/{challengeId}.
type Challenge struct {
	ID           string `firestore:"-"`
	PostID       string `firestore:"postId"`
	PostAuthorID string `firestore:"postAuthorId"`
	ChallengerID string `firestore:"challengerId"`
	// IdempotencyKey is the key the challenge was sent with: the same one again answers this challenge.
	IdempotencyKey string `firestore:"idempotencyKey,omitempty"`
	// ResponseKey is the key of the author's response: the same one again answers this challenge as it is.
	ResponseKey       string             `firestore:"responseKey,omitempty"`
	CurrentLabel      posts.ContentLabel `firestore:"currentLabel"`
	ProposedLabel     posts.ContentLabel `firestore:"proposedLabel"`
	EvidenceLinks     []string           `firestore:"evidenceLinks"`
	Status            ChallengeStatus    `firestore:"status"`
	Stage             ChallengeStage     `firestore:"stage"`
	AuthorResponse    string             `firestore:"authorResponse,omitempty"`
	AssignedReviewers []string           `firestore:"assignedReviewers,omitempty"`
	UpholdVotes       int                `firestore:"upholdVotes"`
	RejectVotes       int                `firestore:"rejectVotes"`
	// OperatorNote is the operator's own note on the decision: never in the public log, never on the wire.
	OperatorNote string    `firestore:"operatorNote,omitempty"`
	CreatedAt    time.Time `firestore:"createdAt"`
	UpdatedAt    time.Time `firestore:"updatedAt"`
}

// ModLogEntry is one sanitized, user-visible entry in posts/{postId}/modLog/{entryId}.
type ModLogEntry struct {
	ID        string     `firestore:"-"`
	Kind      ModLogKind `firestore:"kind"`
	Summary   string     `firestore:"summary"`
	CreatedAt time.Time  `firestore:"createdAt"`
	// Label is the label asked for (opened) or the one the post has now (resolved). The fields from here on are absent
	// on entries written before them.
	Label        posts.ContentLabel `firestore:"label,omitempty"`
	LabelChanged bool               `firestore:"labelChanged,omitempty"`
	DecidedBy    ModLogDecider      `firestore:"decidedBy,omitempty"`
	UpholdVotes  int                `firestore:"upholdVotes,omitempty"`
	RejectVotes  int                `firestore:"rejectVotes,omitempty"`
	// Text is the author's public reply.
	Text string `firestore:"text,omitempty"`
}

// logOpened is the log entry of c as it was opened.
func (c Challenge) logOpened() ModLogEntry {
	return ModLogEntry{Kind: ModLogKindChallengeOpened, Summary: fmt.Sprintf("Classification challenged: %s -> %s", c.CurrentLabel, c.ProposedLabel),
		CreatedAt: c.CreatedAt, Label: c.ProposedLabel}
}

// logReplied is the log entry of the author's answer to c when they did not accept it.
func (c Challenge) logReplied(at time.Time) ModLogEntry {
	return ModLogEntry{Kind: ModLogKindAuthorReplied, Summary: "The author replied", CreatedAt: at.UTC(), Text: c.AuthorResponse}
}

// logResolved is the log entry of c once settled by who.
func (c Challenge) logResolved(who ModLogDecider, at time.Time) ModLogEntry {
	e := ModLogEntry{Kind: ModLogKindChallengeResolved, CreatedAt: at.UTC(), Label: c.CurrentLabel, DecidedBy: who}
	e.Summary = "The label stays " + string(c.CurrentLabel)
	if c.Status == ChallengeStatusUpheld {
		e.Label, e.LabelChanged = c.ProposedLabel, true
		e.Summary = "The label changed to " + string(c.ProposedLabel)
	}
	if who == ModLogByReaders {
		e.UpholdVotes, e.RejectVotes = c.UpholdVotes, c.RejectVotes
	}
	return e
}

// publicHost reports whether host can be a public website: a name with a dot, not an address or a local name. The links
// are opened by the reviewers, never fetched here.
func publicHost(host string) bool {
	host = strings.ToLower(strings.TrimSuffix(host, "."))
	if net.ParseIP(host) != nil || !strings.Contains(host, ".") {
		return false
	}
	for _, local := range []string{".localhost", ".local", ".internal"} {
		if strings.HasSuffix(host, local) {
			return false
		}
	}
	return true
}

// ValidateEvidenceLinks checks 1..3 absolute http(s) URLs.
func ValidateEvidenceLinks(links []string) ([]string, error) {
	if len(links) == 0 || len(links) > maxEvidenceLinks {
		return nil, apierr.Validation("evidence_links", fmt.Sprintf("provide between 1 and %d evidence links", maxEvidenceLinks))
	}
	out := make([]string, 0, len(links))
	for _, raw := range links {
		s := strings.TrimSpace(raw)
		if s == "" || len(s) > maxEvidenceLinkBytes {
			return nil, apierr.Validation("evidence_links", "each evidence link must be a valid http(s) URL")
		}
		u, err := url.Parse(s)
		if err != nil || (u.Scheme != "http" && u.Scheme != "https") || !publicHost(u.Hostname()) {
			return nil, apierr.Validation("evidence_links", "each evidence link must be a valid http(s) URL")
		}
		if !slices.Contains(out, s) {
			out = append(out, s)
		}
	}
	return out, nil
}

// ApplyAuthorResponse advances a challenge from AUTHOR_RESPONSE.
func (c *Challenge) ApplyAuthorResponse(accept bool, note string, now time.Time) {
	c.AuthorResponse = strings.TrimSpace(note)
	c.UpdatedAt = now.UTC()
	if accept {
		c.Status = ChallengeStatusUpheld
		c.Stage = ChallengeStageClosed
		return
	}
	c.Stage = ChallengeStagePeerValidation
}

// ApplyPeerVote tallies a peer vote and resolves on >= 2/3 consensus at quorum,
// or escalates to OPERATOR_REVIEW if split.
func (c *Challenge) ApplyPeerVote(v ChallengeVoteValue, now time.Time) (resolved bool) {
	if v == ChallengeVoteUphold {
		c.UpholdVotes++
	} else {
		c.RejectVotes++
	}
	c.UpdatedAt = now.UTC()
	total := c.UpholdVotes + c.RejectVotes
	if total < peerValidationQuorum {
		return false
	}
	if c.UpholdVotes*3 >= total*2 {
		c.Status = ChallengeStatusUpheld
		c.Stage = ChallengeStageClosed
		return true
	}
	if c.RejectVotes*3 >= total*2 {
		c.Status = ChallengeStatusRejected
		c.Stage = ChallengeStageClosed
		return true
	}
	c.Stage = ChallengeStageOperatorReview
	return false
}

// ApplyOperatorResolution closes a challenge by operator decision.
func (c *Challenge) ApplyOperatorResolution(upheld bool, now time.Time) {
	if upheld {
		c.Status = ChallengeStatusUpheld
	} else {
		c.Status = ChallengeStatusRejected
	}
	c.Stage = ChallengeStageClosed
	c.UpdatedAt = now.UTC()
}

func (c Challenge) toProto() *moderationv1.Challenge {
	return &moderationv1.Challenge{
		ChallengeId:    c.ID,
		PostId:         c.PostID,
		CurrentLabel:   contentLabelToProto(c.CurrentLabel),
		ProposedLabel:  contentLabelToProto(c.ProposedLabel),
		EvidenceLinks:  append([]string(nil), c.EvidenceLinks...),
		Status:         challengeStatusToProto(c.Status),
		Stage:          challengeStageToProto(c.Stage),
		AuthorResponse: c.AuthorResponse,
		UpholdVotes:    i32(c.UpholdVotes),
		RejectVotes:    i32(c.RejectVotes),
		CreatedAt:      timestamppb.New(c.CreatedAt.UTC()),
		UpdatedAt:      timestamppb.New(c.UpdatedAt.UTC()),
	}
}

func (e ModLogEntry) toProto() *moderationv1.ModLogEntry {
	return &moderationv1.ModLogEntry{
		EntryId:   e.ID,
		Kind:      modLogKindToProto(e.Kind),
		Summary:   e.Summary,
		CreatedAt: timestamppb.New(e.CreatedAt.UTC()),

		Label: contentLabelToProto(e.Label), LabelChanged: e.LabelChanged, DecidedBy: modLogDeciders[e.DecidedBy],
		UpholdVotes: i32(e.UpholdVotes), RejectVotes: i32(e.RejectVotes), Text: e.Text,
	}
}

var modLogDeciders = map[ModLogDecider]moderationv1.ModLogDecider{
	ModLogByAuthor:    moderationv1.ModLogDecider_MOD_LOG_DECIDER_AUTHOR,
	ModLogByReaders:   moderationv1.ModLogDecider_MOD_LOG_DECIDER_READERS,
	ModLogByModerator: moderationv1.ModLogDecider_MOD_LOG_DECIDER_MODERATOR,
}

func contentLabelFromProto(l postsv1.ContentLabel) (posts.ContentLabel, bool) {
	switch l {
	case postsv1.ContentLabel_CONTENT_LABEL_FACT:
		return posts.ContentLabelFact, true
	case postsv1.ContentLabel_CONTENT_LABEL_OPINION:
		return posts.ContentLabelOpinion, true
	case postsv1.ContentLabel_CONTENT_LABEL_RUMOR:
		return posts.ContentLabelRumor, true
	case postsv1.ContentLabel_CONTENT_LABEL_HUMOR:
		return posts.ContentLabelHumor, true
	case postsv1.ContentLabel_CONTENT_LABEL_QUESTION:
		return posts.ContentLabelQuestion, true
	default:
		return "", false
	}
}

func contentLabelToProto(l posts.ContentLabel) postsv1.ContentLabel {
	switch l {
	case posts.ContentLabelFact:
		return postsv1.ContentLabel_CONTENT_LABEL_FACT
	case posts.ContentLabelOpinion:
		return postsv1.ContentLabel_CONTENT_LABEL_OPINION
	case posts.ContentLabelRumor:
		return postsv1.ContentLabel_CONTENT_LABEL_RUMOR
	case posts.ContentLabelHumor:
		return postsv1.ContentLabel_CONTENT_LABEL_HUMOR
	case posts.ContentLabelQuestion:
		return postsv1.ContentLabel_CONTENT_LABEL_QUESTION
	default:
		return postsv1.ContentLabel_CONTENT_LABEL_UNSPECIFIED
	}
}

func challengeStatusToProto(s ChallengeStatus) moderationv1.ChallengeStatus {
	switch s {
	case ChallengeStatusOpen:
		return moderationv1.ChallengeStatus_CHALLENGE_STATUS_OPEN
	case ChallengeStatusUpheld:
		return moderationv1.ChallengeStatus_CHALLENGE_STATUS_UPHELD
	case ChallengeStatusRejected:
		return moderationv1.ChallengeStatus_CHALLENGE_STATUS_REJECTED
	case ChallengeStatusWithdrawn:
		return moderationv1.ChallengeStatus_CHALLENGE_STATUS_WITHDRAWN
	default:
		return moderationv1.ChallengeStatus_CHALLENGE_STATUS_UNSPECIFIED
	}
}

func challengeStageToProto(s ChallengeStage) moderationv1.ChallengeStage {
	switch s {
	case ChallengeStageAuthorResponse:
		return moderationv1.ChallengeStage_CHALLENGE_STAGE_AUTHOR_RESPONSE
	case ChallengeStagePeerValidation:
		return moderationv1.ChallengeStage_CHALLENGE_STAGE_PEER_VALIDATION
	case ChallengeStageOperatorReview:
		return moderationv1.ChallengeStage_CHALLENGE_STAGE_OPERATOR_REVIEW
	case ChallengeStageClosed:
		return moderationv1.ChallengeStage_CHALLENGE_STAGE_CLOSED
	default:
		return moderationv1.ChallengeStage_CHALLENGE_STAGE_UNSPECIFIED
	}
}

func modLogKindToProto(k ModLogKind) moderationv1.ModLogKind {
	switch k {
	case ModLogKindLabelSet:
		return moderationv1.ModLogKind_MOD_LOG_KIND_LABEL_SET
	case ModLogKindChallengeOpened:
		return moderationv1.ModLogKind_MOD_LOG_KIND_CHALLENGE_OPENED
	case ModLogKindChallengeResolved:
		return moderationv1.ModLogKind_MOD_LOG_KIND_CHALLENGE_RESOLVED
	case ModLogKindLockdown:
		return moderationv1.ModLogKind_MOD_LOG_KIND_LOCKDOWN
	case ModLogKindTakedown:
		return moderationv1.ModLogKind_MOD_LOG_KIND_TAKEDOWN
	case ModLogKindRestored:
		return moderationv1.ModLogKind_MOD_LOG_KIND_RESTORED
	case ModLogKindAuthorReplied:
		return moderationv1.ModLogKind_MOD_LOG_KIND_AUTHOR_REPLIED
	default:
		return moderationv1.ModLogKind_MOD_LOG_KIND_UNSPECIFIED
	}
}
