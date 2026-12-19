package notifications

import (
	"context"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
)

const (
	settingsCollection = "settings"
	// notificationPrefsDoc is the document id under users/{uid}/settings.
	notificationPrefsDoc = "notifications"
)

// prefsDoc is users/{uid}/settings/notifications. PushOff lists the switched-off groups, so an absent document, an
// empty list and a group added later all mean "on".
type prefsDoc struct {
	PushOff   []string  `firestore:"pushOff"`
	UpdatedAt time.Time `firestore:"updatedAt"`
	// Quiet hours and the pause (P1-9): absent on documents written before them, which read as off.
	QuietOn     bool      `firestore:"quietOn,omitempty"`
	QuietStart  int       `firestore:"quietStart,omitempty"`
	QuietEnd    int       `firestore:"quietEnd,omitempty"`
	QuietZone   string    `firestore:"quietZone,omitempty"`
	PausedUntil time.Time `firestore:"pausedUntil,omitempty"`
	DigestMode  string    `firestore:"digestMode,omitempty"`
}

func (d prefsDoc) prefs() Prefs {
	p := PrefsFromOff(d.PushOff)
	if d.QuietOn {
		p.Quiet = QuietHours{Enabled: true, StartMinute: d.QuietStart, EndMinute: d.QuietEnd, Zone: d.QuietZone}
	}
	p.PausedUntil = utcMicros(d.PausedUntil)
	switch DigestMode(d.DigestMode) {
	case DigestDaily, DigestWeekly:
		p.Digest = DigestMode(d.DigestMode)
	default:
		p.Digest = DigestOff
	}
	return p
}

var _ PrefsRepo = (*FirestoreRepo)(nil)

func (r *FirestoreRepo) prefsRef(uid string) (*firestore.DocumentRef, error) {
	if !ids.ValidUID(uid) {
		return nil, fmt.Errorf("notifications: invalid uid for prefs")
	}
	return r.client.Collection(usersCollection).Doc(uid).Collection(settingsCollection).Doc(notificationPrefsDoc), nil
}

// GetPrefs implements PrefsRepo.
func (r *FirestoreRepo) GetPrefs(ctx context.Context, uid string) (Prefs, error) {
	ref, err := r.prefsRef(uid)
	if err != nil {
		return Prefs{}, err
	}
	snap, err := ref.Get(ctx)
	if status.Code(err) == codes.NotFound {
		return DefaultPrefs(), nil
	}
	if err != nil {
		return Prefs{}, fmt.Errorf("notifications: get prefs: %w", err)
	}
	var d prefsDoc
	if err := snap.DataTo(&d); err != nil {
		return Prefs{}, fmt.Errorf("notifications: decode prefs: %w", err)
	}
	return d.prefs(), nil
}

// SetPrefs implements PrefsRepo: a full replace, skipped when the stored value is already p.
func (r *FirestoreRepo) SetPrefs(ctx context.Context, uid string, p Prefs, now time.Time) (bool, error) {
	cur, err := r.GetPrefs(ctx, uid)
	if err != nil {
		return false, err
	}
	ref, err := r.prefsRef(uid)
	if err != nil {
		return false, err
	}
	if cur == p {
		// Defaults with no document stay a no-write: nothing to store either way.
		return false, nil
	}
	off := p.Off()
	if off == nil {
		off = []string{}
	}
	doc := prefsDoc{PushOff: off, UpdatedAt: now.UTC(), PausedUntil: p.PausedUntil, DigestMode: string(p.Digest)}
	if p.Quiet.Enabled {
		doc.QuietOn, doc.QuietStart, doc.QuietEnd, doc.QuietZone = true, p.Quiet.StartMinute, p.Quiet.EndMinute, p.Quiet.Zone
	}
	if _, err := ref.Set(ctx, doc); err != nil {
		return false, fmt.Errorf("notifications: set prefs: %w", err)
	}
	return true, nil
}
