package identity

// return_rate.go answers "do people come back?" for `opsctl identity return-rate`: of the accounts that signed up long
// enough ago, how many were seen again 30 days or more after signing up. Read-only, and it hands out no more than the
// command needs to count.

import (
	"context"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

const (
	// ReturnAfter is how long after signing up a use of the app counts as coming back.
	ReturnAfter = 30 * 24 * time.Hour
	// ReturnCohortPage is the most accounts ScanReturnCohort reads in one call.
	ReturnCohortPage = 300
)

// ReturnCohortRow is one account of a sign-up window.
type ReturnCohortRow struct {
	UID       string
	Active    bool
	CreatedAt time.Time
	// LastSeenAt is the newest use of any of its sessions, whether or not that session has ended since; zero when none is
	// known. GetMe moves it at most once a day (sessionSeenEvery).
	LastSeenAt time.Time
}

// Returned reports whether the account was used ReturnAfter or more after it was created.
func (r ReturnCohortRow) Returned() bool {
	return !r.LastSeenAt.IsZero() && r.LastSeenAt.Sub(r.CreatedAt) >= ReturnAfter
}

type returnCohortDoc struct {
	Status    string           `firestore:"status"`
	CreatedAt time.Time        `firestore:"createdAt"`
	Sessions  []AccountSession `firestore:"sessions"`
}

// ScanReturnCohort reads one page of the accounts created in [from, to), oldest first, after the row after (nil = from the
// start). A page shorter than limit is the last. Errors carry a code and a fixed phrase only, never a document path, so no
// uid reaches an operator's terminal.
func (r *FirestoreRepo) ScanReturnCohort(ctx context.Context, from, to time.Time, after *ReturnCohortRow, limit int) ([]ReturnCohortRow, error) {
	if limit < 1 || limit > ReturnCohortPage {
		return nil, status.Error(codes.InvalidArgument, "identity: return cohort limit out of range")
	}
	q := r.client.Collection(usersCollection).Select("status", "createdAt", "sessions").
		Where("createdAt", ">=", from).Where("createdAt", "<", to).
		OrderBy("createdAt", firestore.Asc).OrderBy(firestore.DocumentID, firestore.Asc).Limit(limit)
	if after != nil {
		q = q.StartAfter(after.CreatedAt, after.UID)
	}
	snaps, err := q.Documents(ctx).GetAll()
	if err != nil {
		return nil, baselineCodeOnlyErr("identity: return cohort scan users", err)
	}
	rows := make([]ReturnCohortRow, 0, len(snaps))
	for _, s := range snaps {
		var d returnCohortDoc
		if err := s.DataTo(&d); err != nil {
			return nil, status.Error(codes.DataLoss, "identity: return cohort decode user")
		}
		row := ReturnCohortRow{UID: s.Ref.ID, Active: statusFromString(d.Status) == AccountStatusActive, CreatedAt: d.CreatedAt}
		for _, seen := range d.Sessions {
			if seen.LastSeenAt.After(row.LastSeenAt) {
				row.LastSeenAt = seen.LastSeenAt
			}
		}
		rows = append(rows, row)
	}
	return rows, nil
}
