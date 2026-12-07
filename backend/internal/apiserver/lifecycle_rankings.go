package apiserver

import (
	"context"
	"io"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/rankings"
)

type rankingsCheckpoint struct {
	Done bool `json:"done"`
}

func rankingsEraserStep(repo *rankings.FirestoreRepo) identity.StepEraser {
	return eraserStep[rankingsCheckpoint]{
		name: "rankings",
		purge: func(ctx context.Context, uid string, _ rankingsCheckpoint) (rankingsCheckpoint, bool, error) {
			if err := repo.PurgeUser(ctx, uid); err != nil {
				return rankingsCheckpoint{}, false, err
			}
			return rankingsCheckpoint{Done: true}, true, nil
		},
	}
}

type rankingsSection struct{ repo *rankings.FirestoreRepo }

func (rankingsSection) Name() string { return "rankings" }

func (s rankingsSection) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	return s.repo.ExportUser(ctx, uid, w)
}

func registerRankingsLifecycle(l *identity.Lifecycle, repo *rankings.FirestoreRepo) error {
	if err := l.RegisterEraser(identity.BeforeIdentity, rankingsEraserStep(repo)); err != nil {
		return err
	}
	return l.RegisterExportSection(rankingsSection{repo: repo})
}
