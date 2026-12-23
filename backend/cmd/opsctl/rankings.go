package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"

	"github.com/dzeroth/dzeroth/backend/internal/rankings"
)

const rankingsUsage = `  opsctl rankings migrate-city --project P [--dry-run]   (one-off per project, safe to repeat: renames districtCode and
                          districtName to cityCode and cityName, and deletes the boards stored under old keys. Run it only
                          after every serving revision has the City rename: older code reads the old names)
`

type cityNameMigrator interface {
	MigrateCityNames(ctx context.Context, dryRun bool) (rankings.CityNamesMigration, error)
}

func rankingsCommand(ctx context.Context, args []string, in io.Reader, out, errOut io.Writer, open opener) int {
	project, dryRun, err := parseRankingsArgs(args, errOut)
	if err != nil {
		if !errors.Is(err, flag.ErrHelp) {
			fmt.Fprintf(errOut, "%v\n", err)
		}
		fmt.Fprintf(errOut, "usage:\n%s", rankingsUsage)
		return 2
	}
	if !dryRun && isProd(project) && !confirmed(in, out, project) {
		fmt.Fprintln(errOut, "aborted: confirmation did not match")
		return 1
	}
	b, err := open(ctx, project)
	if err != nil {
		fmt.Fprintf(errOut, "open backends: %v\n", err)
		return 1
	}
	defer b.close()
	if b.cityNames == nil {
		fmt.Fprintln(errOut, "rankings: no rankings store configured")
		return 1
	}
	res, err := b.cityNames.MigrateCityNames(ctx, dryRun)
	verb := "migrated"
	if dryRun {
		verb = "dry-run: would migrate"
	}
	fmt.Fprintf(out, "%s profiles=%d daily_scores=%d old_boards_deleted=%d\n", verb, res.Profiles, res.DailyScores, res.Boards)
	if err != nil {
		fmt.Fprintf(errOut, "rankings migrate-city stopped, run it again to continue: %v\n", err)
		return 1
	}
	if res.BoardsPending {
		fmt.Fprintln(out, "boards: the published boards still use the old names; run this again after the next daily rollup (02:30 IST)")
	}
	return 0
}

func parseRankingsArgs(args []string, errOut io.Writer) (project string, dryRun bool, err error) {
	if len(args) == 0 || args[0] != "migrate-city" {
		return "", false, errors.New("rankings: needs the sub-command migrate-city")
	}
	fs := flag.NewFlagSet("rankings migrate-city", flag.ContinueOnError)
	fs.SetOutput(errOut)
	fs.StringVar(&project, "project", "", "GCP project id (required)")
	fs.BoolVar(&dryRun, "dry-run", false, "count what would change, write nothing")
	if err := fs.Parse(args[1:]); err != nil {
		return "", false, err
	}
	if fs.NArg() > 0 {
		return "", false, fmt.Errorf("rankings: unexpected argument %q", fs.Arg(0))
	}
	if project == "" {
		return "", false, errors.New("rankings: --project is required")
	}
	return project, dryRun, nil
}
