//go:build integration

package main

import (
	"context"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/moderation"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

// seededModRepo is the real moderation repo with staffRoles/{testActorUID} = PLATFORM_MODERATOR written directly, so the
// in-transaction role check of Resolve passes for the test's actor.
func seededModRepo(t *testing.T, client *firestore.Client) *moderation.FirestoreRepo {
	t.Helper()
	if _, err := client.Collection("staffRoles").Doc(testActorUID).Set(context.Background(),
		map[string]any{"role": string(moderation.RolePlatformModerator), "grantedBy": "", "grantedAt": time.Now()}); err != nil {
		t.Fatalf("seed staff: %v", err)
	}
	return moderation.NewFirestoreRepo(client, quota.New(client))
}
