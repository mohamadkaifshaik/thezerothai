package identity

// sessions.go is where an account is signed in (ListSessions) and ending one of those sessions (EndSession). A session is
// a sign-in: a refresh keeps the ID token's auth_time, so auth_time (whole seconds) names it. Kept on users/{uid}.sessions:
// when it signed in, the kind of app (x-dz-client) and the day it was last used. No address, place or device name.

import (
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"strconv"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
	"google.golang.org/protobuf/types/known/timestamppb"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/clientinfo"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	sessionsField = "sessions"
	// sessionSeenEvery is how stale a session's last use may get before GetMe writes it again.
	sessionSeenEvery = 24 * time.Hour
	// sessionListedFor is how long after its last use a session is listed; then it is forgotten.
	sessionListedFor = 90 * 24 * time.Hour
	// maxOpenSessions and maxEndedSessions bound the field. An ended one can never be forgotten while the session cut does
	// not cover it: its refresh token still works at Firebase, so forgetting it would let it back in.
	maxOpenSessions  = 20
	maxEndedSessions = 40

	limitEndedSessions = "ended_sessions"
	// AuditEventSessionEnded is the auth_event value of EndSession's audit line.
	AuditEventSessionEnded = "session_ended"
	sessionWriteTimeout    = 2 * time.Second
)

var errTooManyEndedSessions = errors.New("identity: too many ended sessions")

// AccountSession is one sign-in of an account.
type AccountSession struct {
	SignedInAt time.Time `firestore:"signedInAt" json:"s"`
	Platform   string    `firestore:"platform,omitempty" json:"p,omitempty"`
	LastSeenAt time.Time `firestore:"lastSeenAt" json:"l"`
	Ended      bool      `firestore:"ended,omitempty" json:"e,omitempty"`
}

// ID is the session's id on the wire.
func (s AccountSession) ID() string { return strconv.FormatInt(s.SignedInAt.Unix(), 10) }

func (s AccountSession) is(authTime time.Time) bool { return s.SignedInAt.Unix() == authTime.Unix() }

// encodeSessions keeps Profile comparable, like HomeTabsEnc. "" = none.
func encodeSessions(in []AccountSession) string {
	if len(in) == 0 {
		return ""
	}
	b, err := json.Marshal(in)
	if err != nil { // times and strings cannot fail to marshal
		return ""
	}
	return string(b)
}

func decodeSessions(enc string) []AccountSession {
	if enc == "" {
		return nil
	}
	var out []AccountSession
	if err := json.Unmarshal([]byte(enc), &out); err != nil {
		return nil
	}
	return out
}

// Sessions returns the account's sessions (a fresh slice; nil = none known).
func (p Profile) Sessions() []AccountSession { return decodeSessions(p.SessionsEnc) }

// keptSessions is all without what can be forgotten: every session before the cut (the cut refuses it), the open ones
// not used for sessionListedFor, and the longest unused open ones over maxOpenSessions.
func keptSessions(all []AccountSession, cut, now time.Time) []AccountSession {
	out := slices.DeleteFunc(slices.Clone(all), func(s AccountSession) bool {
		return s.SignedInAt.Before(cut) || (!s.Ended && now.Sub(s.LastSeenAt) > sessionListedFor)
	})
	slices.SortStableFunc(out, func(a, b AccountSession) int { return b.LastSeenAt.Compare(a.LastSeenAt) })
	open := 0
	return slices.DeleteFunc(out, func(s AccountSession) bool {
		if s.Ended {
			return false
		}
		open++
		return open > maxOpenSessions
	})
}

// seenSession is all with the session of authTime used now on platform, and whether that changes what is stored: a new
// session, or one last seen sessionSeenEvery ago. An ended session never comes back.
func seenSession(all []AccountSession, authTime time.Time, platform string, cut, now time.Time) ([]AccountSession, bool) {
	at := slices.IndexFunc(all, func(s AccountSession) bool { return s.is(authTime) })
	if at >= 0 && (all[at].Ended || now.Sub(all[at].LastSeenAt) < sessionSeenEvery) {
		return all, false
	}
	next := slices.Clone(all)
	seen := AccountSession{SignedInAt: authTime.UTC().Truncate(time.Second), Platform: platform, LastSeenAt: now.UTC().Truncate(time.Second)}
	if at >= 0 {
		next[at] = seen
	} else {
		next = append(next, seen)
	}
	return keptSessions(next, cut, now), true
}

// SessionWasHeader is the request header of the GetMe the app sends right after it confirmed the person again (a new
// sign-in at Firebase, so a new auth_time) on a device that stays signed in: the auth_time, in Unix seconds, of the
// session that device had until then.
const SessionWasHeader = "X-Dz-Session-Was"

type sessionWasKey struct{}

// WithSessionWas stamps SessionWasHeader's value into ctx; anything but a positive whole number is ignored.
func WithSessionWas(ctx context.Context, header string) context.Context {
	sec, err := strconv.ParseInt(header, 10, 64)
	if err != nil || sec <= 0 {
		return ctx
	}
	return context.WithValue(ctx, sessionWasKey{}, time.Unix(sec, 0).UTC())
}

func sessionWas(ctx context.Context) time.Time {
	was, _ := ctx.Value(sessionWasKey{}).(time.Time)
	return was
}

// continuedSession is all without the open session of was, which the session of authTime continues on the same device,
// and whether that changes anything. Only an earlier session on the same platform is taken over, and never an ended one:
// it must stay refused. The caller's word is enough, as nothing is lost by a wrong one: a session still in use is noted
// again by its next GetMe.
func continuedSession(all []AccountSession, was, authTime time.Time, platform string) ([]AccountSession, bool) {
	if was.IsZero() || was.Unix() >= authTime.Unix() {
		return all, false
	}
	at := slices.IndexFunc(all, func(s AccountSession) bool { return s.is(was) && !s.Ended && s.Platform == platform })
	if at < 0 {
		return all, false
	}
	return slices.Delete(slices.Clone(all), at, at+1), true
}

// notedSession is all after a use of the session of authTime on platform (seenSession), which continues that of was
// (continuedSession), and whether that changes what is stored.
func notedSession(all []AccountSession, was, authTime time.Time, platform string, cut, now time.Time) ([]AccountSession, bool) {
	next, continued := continuedSession(all, was, authTime, platform)
	next, seen := seenSession(next, authTime, platform, cut, now)
	return next, continued || seen
}

// endedSession is all with the session id ended, and whether that changes anything.
func endedSession(all []AccountSession, id string, cut, now time.Time) ([]AccountSession, bool, error) {
	next := keptSessions(all, cut, now)
	at := slices.IndexFunc(next, func(s AccountSession) bool { return s.ID() == id })
	if at < 0 || next[at].Ended {
		return all, false, nil
	}
	ended := 0
	for _, s := range next {
		if s.Ended {
			ended++
		}
	}
	if ended >= maxEndedSessions {
		return all, false, errTooManyEndedSessions
	}
	next[at].Ended = true
	return next, true, nil
}

// UpdateSessions implements Repo: one transaction, the users/{uid} read and, when change changed something, a field-level
// update of sessions. A missing document is ErrNotFound and is never re-created.
func (r *FirestoreRepo) UpdateSessions(ctx context.Context, uid string, change func(p Profile) ([]AccountSession, bool, error)) (bool, error) {
	wrote := false
	_, err := store.RunTransaction(ctx, r.client, func(_ context.Context, tx *firestore.Transaction) error {
		wrote = false
		snap, err := tx.Get(r.userRef(uid))
		if err != nil {
			if status.Code(err) == codes.NotFound {
				return ErrNotFound
			}
			return fmt.Errorf("identity: get user: %w", err)
		}
		var d userDoc
		if err := snap.DataTo(&d); err != nil {
			return fmt.Errorf("identity: decode user: %w", err)
		}
		next, changed, err := change(d.toProfile(uid))
		if err != nil || !changed {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		b.Update(r.userRef(uid), []firestore.Update{{Path: sessionsField, Value: next}})
		wrote = true
		return b.Err()
	})
	return wrote && err == nil, err
}

// noteSession records the caller's session as used today: nothing while the cached profile p says so already (no read, no
// write), else one transaction, so about one write a day per signed-in device. Best effort: it never fails GetMe.
func (s *service) noteSession(ctx context.Context, p Profile) {
	claims, ok := authn.ClaimsFromContext(ctx)
	if !ok || claims.AuthTime.IsZero() || s.features == nil || !slices.Contains(s.features.EnabledFeatures(p.UserID), DeviceSignOutFlag) {
		return
	}
	now := s.now()
	platform, was := string(clientinfo.FromContext(ctx).Platform), sessionWas(ctx)
	if _, changed := notedSession(p.Sessions(), was, claims.AuthTime, platform, p.SessionsValidAfter, now); !changed {
		return
	}
	wctx, cancel := context.WithTimeout(ctx, sessionWriteTimeout)
	defer cancel()
	wrote, err := s.repo.UpdateSessions(wctx, p.UserID, func(cur Profile) ([]AccountSession, bool, error) {
		next, changed := notedSession(cur.Sessions(), was, claims.AuthTime, platform, cur.SessionsValidAfter, now)
		return next, changed, nil
	})
	if wrote || err != nil {
		s.cache.InvalidateProfile(p.UserID)
	}
	if err != nil {
		s.auditLog().WarnContext(ctx, "session_note_failed", "uid_hash", logger.HashUID(p.UserID), "error", logger.CauseChain(logger.RedactErr(err, p.UserID)))
	}
}

// SessionEnded implements authn.EndedSessions from the cached profile (as SessionsValidAfter).
func (s *service) SessionEnded(ctx context.Context, uid string, authTime time.Time) (bool, error) {
	p, err := s.getProfileCached(ctx, uid)
	if err != nil {
		if isProfileNotFound(err) {
			return false, nil
		}
		return false, err
	}
	return p.SessionEnded(authTime), nil
}

// SessionEnded reports whether the session of authTime was ended from another device.
func (p Profile) SessionEnded(authTime time.Time) bool {
	return slices.ContainsFunc(p.Sessions(), func(s AccountSession) bool { return s.Ended && s.is(authTime) })
}

// AccountSessions lists and ends the account's sessions. *service implements it.
type AccountSessions interface {
	// ListSessions is uid's open sessions, the one of authTime first (also when it is not recorded yet), then by last use.
	ListSessions(ctx context.Context, uid string, authTime time.Time) ([]AccountSession, error)
	// EndSession ends the session id; one that is unknown or already ended is a no-op.
	EndSession(ctx context.Context, uid, id string) error
}

var _ AccountSessions = (*service)(nil)

// ListSessions implements AccountSessions.
func (s *service) ListSessions(ctx context.Context, uid string, authTime time.Time) ([]AccountSession, error) {
	p, err := s.getProfileCached(ctx, uid)
	if err != nil {
		return nil, err
	}
	now := s.now()
	all, _ := seenSession(p.Sessions(), authTime, string(clientinfo.FromContext(ctx).Platform), p.SessionsValidAfter, now)
	out := slices.DeleteFunc(keptSessions(all, p.SessionsValidAfter, now), func(s AccountSession) bool { return s.Ended })
	slices.SortStableFunc(out, func(a, b AccountSession) int {
		return cmp.Or(-cmp.Compare(btoi(a.is(authTime)), btoi(b.is(authTime))), b.LastSeenAt.Compare(a.LastSeenAt))
	})
	return out, nil
}

func btoi(b bool) int {
	if b {
		return 1
	}
	return 0
}

// EndSession implements AccountSessions: one UpdateSessions transaction, then the session's push registrations are dropped
// (so a lost phone stops getting notifications, and no other device does) and one NOTICE audit line. The drop runs on a repeat too: a failed one answers
// an error the app sends again.
func (s *service) EndSession(ctx context.Context, uid, id string) error {
	now := s.now()
	wrote, err := s.repo.UpdateSessions(ctx, uid, func(p Profile) ([]AccountSession, bool, error) {
		return endedSession(p.Sessions(), id, p.SessionsValidAfter, now)
	})
	s.cache.InvalidateProfile(uid)
	switch {
	case errors.Is(err, ErrNotFound):
		return notFoundErr()
	case errors.Is(err, errTooManyEndedSessions):
		return apierr.New(connect.CodeResourceExhausted, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, "too many sessions were signed out one by one").
			WithMeta("limit", limitEndedSessions)
	case err != nil:
		return logger.RedactErr(fmt.Errorf("identity: end session: %w", err), uid)
	}
	if sec, err := strconv.ParseInt(id, 10, 64); err == nil && s.push != nil {
		if _, err := s.push.DropPushRegistrationsOf(ctx, uid, time.Unix(sec, 0).UTC()); err != nil {
			return pushDropErr(uid, err)
		}
	}
	s.auditLog().Log(ctx, logger.LevelNotice, "auth_event", append([]any{
		"auth_event", AuditEventSessionEnded, "uid_hash", logger.HashUID(uid), "wrote", wrote,
	}, logger.TraceAttrs(ctx)...)...)
	return nil
}

// PushDropper drops push registrations by the sign-in that made them (notifications' repository; identity never imports
// it). Each answers how many it dropped, and is idempotent.
type PushDropper interface {
	// DropPushRegistrationsBefore drops those of uid's sign-ins before cut.
	DropPushRegistrationsBefore(ctx context.Context, uid string, cut time.Time) (int, error)
	// DropPushRegistrationsOf drops those that may belong to the one sign-in of signedInAt.
	DropPushRegistrationsOf(ctx context.Context, uid string, signedInAt time.Time) (int, error)
}

// WithPushDrop wires the drop of ended sessions' push registrations.
func WithPushDrop(d PushDropper) Option {
	return func(s *service) { s.push = d }
}

// dropPushBefore drops the push registrations of the sessions a cut ended, so a lost phone stops getting notifications.
// A failure is UNAVAILABLE: the app sends the call again, and every step before it is safe to repeat.
func (s *service) dropPushBefore(ctx context.Context, uid string, cut time.Time) error {
	if s.push == nil {
		return nil
	}
	if _, err := s.push.DropPushRegistrationsBefore(ctx, uid, cut); err != nil {
		return pushDropErr(uid, err)
	}
	return nil
}

func pushDropErr(uid string, err error) error {
	return apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "please try again").
		WithCause(logger.RedactErr(fmt.Errorf("identity: end sessions: drop push: %w", err), uid))
}

// sessionsOn guards both RPCs with the flag EndOtherSessions rides: only under it is an ended session refused.
func (s *Server) sessionsOn(ctx context.Context) (string, AccountSessions, error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return "", nil, err
	}
	var enabled func(uid, name string) bool
	if s.flags != nil {
		enabled = s.flags.Enabled
	}
	if err := flags.Guard(ctx, enabled, uid, DeviceSignOutFlag); err != nil {
		return "", nil, flags.DisabledError().WithMeta("feature", DeviceSignOutFlag)
	}
	svc, ok := s.svc.(AccountSessions)
	if !ok {
		return "", nil, connect.NewError(connect.CodeUnimplemented, errors.New("identity: sessions are not wired"))
	}
	return uid, svc, nil
}

// ListSessions implements the RPC.
func (s *Server) ListSessions(ctx context.Context, _ *connect.Request[identityv1.ListSessionsRequest]) (*connect.Response[identityv1.ListSessionsResponse], error) {
	uid, svc, err := s.sessionsOn(ctx)
	if err != nil {
		return nil, err
	}
	claims, _ := authn.ClaimsFromContext(ctx)
	sessions, err := svc.ListSessions(ctx, uid, claims.AuthTime)
	if err != nil {
		return nil, err
	}
	out := &identityv1.ListSessionsResponse{}
	for _, v := range sessions {
		out.Sessions = append(out.Sessions, &identityv1.AccountSession{
			Id: v.ID(), Platform: sessionPlatform(v.Platform), SignedInAt: timestamppb.New(v.SignedInAt),
			LastSeenAt: timestamppb.New(v.LastSeenAt), Current: v.is(claims.AuthTime),
		})
	}
	return connect.NewResponse(out), nil
}

func sessionPlatform(p string) identityv1.SessionPlatform {
	switch clientinfo.Platform(p) {
	case clientinfo.PlatformAndroid:
		return identityv1.SessionPlatform_SESSION_PLATFORM_ANDROID
	case clientinfo.PlatformIOS:
		return identityv1.SessionPlatform_SESSION_PLATFORM_IOS
	case clientinfo.PlatformWeb:
		return identityv1.SessionPlatform_SESSION_PLATFORM_WEB
	}
	return identityv1.SessionPlatform_SESSION_PLATFORM_UNSPECIFIED
}

// EndSession implements the RPC: a recent sign-in, then AccountSessions.EndSession.
func (s *Server) EndSession(ctx context.Context, req *connect.Request[identityv1.EndSessionRequest]) (*connect.Response[identityv1.EndSessionResponse], error) {
	uid, svc, err := s.sessionsOn(ctx)
	if err != nil {
		return nil, err
	}
	if err := authn.RequireRecentSignIn(ctx, s.reauthMaxAge, s.now()); err != nil {
		return nil, err
	}
	id := req.Msg.GetSessionId()
	claims, _ := authn.ClaimsFromContext(ctx)
	sec, err := strconv.ParseInt(id, 10, 64)
	if err != nil || sec <= 0 || sec == claims.AuthTime.Unix() {
		return nil, apierr.Validation("session_id", "session_id must be another session of the account")
	}
	if err := svc.EndSession(ctx, uid, id); err != nil {
		return nil, err
	}
	return connect.NewResponse(&identityv1.EndSessionResponse{}), nil
}
