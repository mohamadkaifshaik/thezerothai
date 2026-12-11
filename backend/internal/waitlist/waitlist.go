// Package waitlist stores pre-launch signups from the public landing page: an email address and the app store the
// person is waiting for (Android, iOS or both), so the founder can tell them once when the store listings go live.
//
// The entry is not linked to any account and nothing else in the backend reads it. One document per normalized
// email (the id is a SHA-256 of it), so a second signup with the same address never creates a duplicate: it widens
// the platform to "both" when the two differ and otherwise changes nothing. Only the Go API writes it, through the
// public POST /waitlist route (handler.go); operators export and mark entries with `opsctl waitlist`.
// See docs/runbooks/WAITLIST_LAUNCH.md.
package waitlist

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"net/mail"
	"strings"
	"time"
)

// Collection is the Firestore collection that holds one document per subscriber.
const Collection = "waitlist"

// Platform is the store a subscriber wants to hear about.
type Platform string

const (
	Android Platform = "android"
	IOS     Platform = "ios"
	Both    Platform = "both"
)

// ParsePlatform accepts android, ios or both (case-insensitive).
func ParsePlatform(s string) (Platform, bool) {
	switch p := Platform(strings.ToLower(strings.TrimSpace(s))); p {
	case Android, IOS, Both:
		return p, true
	}
	return "", false
}

// Merge combines the platform already stored with a new request: the same value stays, different values become Both.
func Merge(stored, requested Platform) Platform {
	if stored == "" {
		return requested
	}
	if stored == requested {
		return stored
	}
	return Both
}

// Covers reports whether a subscriber on p wants the launch notice for store (Android or IOS).
func (p Platform) Covers(store Platform) bool {
	return p == store || p == Both
}

// Status is a subscriber's lifecycle state.
type Status string

const (
	// StatusSubscribed: waiting for at least one launch notice.
	StatusSubscribed Status = "subscribed"
	// StatusNotified: every launch notice the subscriber asked for has been sent.
	StatusNotified Status = "notified"
)

// Sources are where on the landing page the form was sent from; anything else is stored as SourceLanding.
var sources = map[string]bool{
	"hero": true, "hero_play": true, "hero_appstore": true, "nav": true,
	"download": true, "download_play": true, "download_appstore": true, "footer": true,
}

// SourceLanding is the fallback source.
const SourceLanding = "landing"

// NormalizeSource maps an unknown or empty source to SourceLanding.
func NormalizeSource(s string) string {
	s = strings.ToLower(strings.TrimSpace(s))
	if sources[s] {
		return s
	}
	return SourceLanding
}

// ErrInvalidEmail is returned by NormalizeEmail for anything that is not a plain, deliverable-looking address.
var ErrInvalidEmail = errors.New("waitlist: invalid email address")

const (
	maxEmailLen = 254
	maxLocalLen = 64
)

// NormalizeEmail trims and lowercases an address and checks that it is a single bare address (no display name, no
// comments, ASCII only), at most 254 bytes, with a dotted domain. It does not check that the mailbox exists.
func NormalizeEmail(raw string) (string, error) {
	s := strings.ToLower(strings.TrimSpace(raw))
	if s == "" || len(s) > maxEmailLen {
		return "", ErrInvalidEmail
	}
	for _, r := range s {
		if r <= ' ' || r > '~' {
			return "", ErrInvalidEmail
		}
	}
	addr, err := mail.ParseAddress(s)
	if err != nil || addr.Name != "" || addr.Address != s {
		return "", ErrInvalidEmail
	}
	at := strings.LastIndexByte(s, '@')
	local, domain := s[:at], s[at+1:]
	if local == "" || len(local) > maxLocalLen || strings.HasPrefix(domain, "[") {
		return "", ErrInvalidEmail
	}
	labels := strings.Split(domain, ".")
	if len(labels) < 2 {
		return "", ErrInvalidEmail
	}
	for _, l := range labels {
		if l == "" || len(l) > 63 || strings.HasPrefix(l, "-") || strings.HasSuffix(l, "-") {
			return "", ErrInvalidEmail
		}
	}
	if tld := labels[len(labels)-1]; len(tld) < 2 {
		return "", ErrInvalidEmail
	}
	return s, nil
}

// DocID is the document id for a normalized email: "e_" and the hex SHA-256, so the address never appears in a path
// or a log line.
func DocID(normalizedEmail string) string {
	sum := sha256.Sum256([]byte(normalizedEmail))
	return "e_" + hex.EncodeToString(sum[:])
}

// Entry is one stored subscriber.
type Entry struct {
	Email             string    `firestore:"email"`
	Platform          Platform  `firestore:"platform"`
	Source            string    `firestore:"source"`
	Status            Status    `firestore:"status"`
	CreatedAt         time.Time `firestore:"createdAt"`
	UpdatedAt         time.Time `firestore:"updatedAt"`
	NotifiedAndroidAt time.Time `firestore:"notifiedAndroidAt,omitempty"`
	NotifiedIOSAt     time.Time `firestore:"notifiedIOSAt,omitempty"`
}

// NotifiedFor reports whether the launch notice for store was already sent to this entry.
func (e Entry) NotifiedFor(store Platform) bool {
	if store == Android {
		return !e.NotifiedAndroidAt.IsZero()
	}
	return !e.NotifiedIOSAt.IsZero()
}

// Signup is one validated form submission.
type Signup struct {
	Email    string // normalized
	Platform Platform
	Source   string
}

// Outcome says what Join did.
type Outcome struct {
	// Created is true for a new subscriber, false when the email was already on the list.
	Created bool
	// Platform is the stored platform after the call.
	Platform Platform
}

// Store is the persistence seam the HTTP handler and opsctl use.
type Store interface {
	// Join adds the signup or, for an email already on the list, merges the platform. Idempotent.
	Join(ctx context.Context, s Signup, now time.Time) (Outcome, error)
}

// Admin is the operator side (opsctl).
type Admin interface {
	// Pending lists entries that want the launch notice for store (Android or IOS) and have not had it yet.
	Pending(ctx context.Context, store Platform) ([]Entry, error)
	// MarkNotified records that the launch notice for store was sent to each email; it returns how many entries changed.
	MarkNotified(ctx context.Context, store Platform, emails []string, now time.Time) (int, error)
	// Counts returns the number of entries per stored platform.
	Counts(ctx context.Context) (map[Platform]int, error)
	// Remove deletes the entry for one email (an unsubscribe or erasure request); false when there was none.
	Remove(ctx context.Context, email string) (bool, error)
}

// applyJoin is the pure merge rule shared by the Firestore and in-memory stores. existing is nil for a new email.
func applyJoin(existing *Entry, s Signup, now time.Time) (Entry, Outcome) {
	if existing == nil {
		e := Entry{Email: s.Email, Platform: s.Platform, Source: s.Source, Status: StatusSubscribed, CreatedAt: now, UpdatedAt: now}
		return e, Outcome{Created: true, Platform: e.Platform}
	}
	e := *existing
	merged := Merge(e.Platform, s.Platform)
	if merged != e.Platform {
		e.Platform = merged
		e.UpdatedAt = now
		// A newly added store has not been announced yet.
		if e.Status == StatusNotified && (!e.NotifiedFor(Android) || !e.NotifiedFor(IOS)) {
			e.Status = StatusSubscribed
		}
	}
	return e, Outcome{Created: false, Platform: e.Platform}
}

// applyNotified marks store as sent on e and settles the status; changed is false when it was already marked.
func applyNotified(e Entry, store Platform, now time.Time) (Entry, bool) {
	if e.NotifiedFor(store) || !e.Platform.Covers(store) {
		return e, false
	}
	if store == Android {
		e.NotifiedAndroidAt = now
	} else {
		e.NotifiedIOSAt = now
	}
	done := (!e.Platform.Covers(Android) || e.NotifiedFor(Android)) && (!e.Platform.Covers(IOS) || e.NotifiedFor(IOS))
	if done {
		e.Status = StatusNotified
	}
	e.UpdatedAt = now
	return e, true
}
