package main

import (
	"bufio"
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

const identityReturnRateUsage = `  opsctl identity return-rate --project P --as-of YYYY-MM-DD [--exclude-file F]
                          (read-only: do people come back? counted = ACTIVE accounts created 67 to 37 days before the
                          start of that day (IST), returned = those of them used 30 days or more after they were created.
                          Prints totals only, and "too few to judge" under 100 counted. --exclude-file lists one user id
                          per line (blank lines and # comments are skipped): starter and test accounts, which would
                          otherwise count as people. Deleted accounts are gone from both numbers, so the real rate is a
                          little lower. Costs one Firestore read per account in the window)
`

const (
	// The sign-up window, counted back from --as-of: 30 days of sign-ups, each with 30 days to pass and a week to come back in.
	returnRateOldest = 67 * 24 * time.Hour
	returnRateNewest = 37 * 24 * time.Hour
	// returnRateMinCounted is the least accounts the rate says anything about.
	returnRateMinCounted = 100
	// returnRateMaxAge bounds how far back --as-of goes. A session unused for 90 days is forgotten, so an older date would
	// lose people who did come back.
	returnRateMaxAge = 50 * 24 * time.Hour
)

// returnCohortReader is identity.FirestoreRepo's ScanReturnCohort.
type returnCohortReader interface {
	ScanReturnCohort(ctx context.Context, from, to time.Time, after *identity.ReturnCohortRow, limit int) ([]identity.ReturnCohortRow, error)
}

// identityReturnRateCommand is `opsctl identity return-rate`, the number the Plus opening waits for. It writes nothing, so
// it asks no confirmation, and no output or error of it names an account.
func identityReturnRateCommand(ctx context.Context, args []string, out, errOut io.Writer, open opener, now func() time.Time) int {
	fs := flag.NewFlagSet("identity return-rate", flag.ContinueOnError)
	fs.SetOutput(errOut)
	project := fs.String("project", "", "GCP project id (required)")
	asOfFlag := fs.String("as-of", "", "the day the window is counted back from, YYYY-MM-DD in IST (required)")
	excludeFile := fs.String("exclude-file", "", "file of user ids to leave out, one per line")
	if err := fs.Parse(args); err != nil {
		return 2
	}
	usageErr := func(format string, a ...any) int {
		fmt.Fprintf(errOut, format+"\n%s", append(a, identityReturnRateUsage)...)
		return 2
	}
	switch {
	case fs.NArg() > 0:
		return usageErr("unexpected argument %q", fs.Arg(0))
	case *project == "":
		return usageErr("--project is required (there is no default project)")
	case *asOfFlag == "":
		return usageErr("--as-of is required")
	}
	asOf, err := time.ParseInLocation(time.DateOnly, *asOfFlag, istZone)
	switch {
	case err != nil:
		return usageErr("--as-of must be a date like 2027-03-31")
	case asOf.After(now()):
		return usageErr("--as-of is in the future")
	case now().Sub(asOf) > returnRateMaxAge:
		return usageErr("--as-of is more than %d days ago: sessions unused for 90 days are forgotten, so the rate would be too low", int(returnRateMaxAge.Hours()/24))
	}
	excluded, err := readExcludedUIDs(*excludeFile)
	if err != nil {
		fmt.Fprintln(errOut, err)
		return 2
	}
	b, err := open(ctx, *project)
	if err != nil {
		fmt.Fprintf(errOut, "open backends: %v\n", baselinePageErr("return-rate", err))
		return 1
	}
	defer b.close()
	if b.returnCohort == nil {
		fmt.Fprintln(errOut, "identity return-rate: no identity store configured")
		return 1
	}
	counted, returned, err := countReturnRate(ctx, b.returnCohort, asOf, excluded)
	if err != nil {
		fmt.Fprintln(errOut, baselinePageErr("return-rate", err))
		return 1
	}
	answer := "too few to judge"
	if counted >= returnRateMinCounted {
		answer = fmt.Sprintf("%.1f in 100 came back", 100*float64(returned)/float64(counted))
	}
	fmt.Fprintf(out, "return-rate project=%s as_of=%s counted=%d returned=%d: %s\n", *project, *asOfFlag, counted, returned, answer)
	return 0
}

// countReturnRate counts the ACTIVE accounts created in [asOf-67d, asOf-37d) that are not excluded, and those of them that
// came back.
func countReturnRate(ctx context.Context, r returnCohortReader, asOf time.Time, excluded map[string]struct{}) (counted, returned int, err error) {
	from, to := asOf.Add(-returnRateOldest), asOf.Add(-returnRateNewest)
	var after *identity.ReturnCohortRow
	for range maxPurgeCalls {
		cctx, cancel := context.WithTimeout(ctx, callTimeout)
		rows, err := r.ScanReturnCohort(cctx, from, to, after, identity.ReturnCohortPage)
		cancel()
		if err != nil {
			return 0, 0, err
		}
		for _, row := range rows {
			if _, skip := excluded[row.UID]; skip || !row.Active {
				continue
			}
			counted++
			if row.Returned() {
				returned++
			}
		}
		if len(rows) < identity.ReturnCohortPage {
			return counted, returned, nil
		}
		after = &rows[len(rows)-1]
	}
	return 0, 0, errors.New("the scan did not finish within the call limit")
}

// readExcludedUIDs reads the --exclude-file. A line that is no user id is refused by its number, never by its text: a
// handle or an email there would silently exclude nobody.
func readExcludedUIDs(path string) (map[string]struct{}, error) {
	if path == "" {
		return nil, nil
	}
	f, err := os.Open(path) //nolint:gosec // G304: operator-chosen file
	if err != nil {
		return nil, fmt.Errorf("--exclude-file: %w", err)
	}
	defer func() { _ = f.Close() }()
	uids := map[string]struct{}{}
	lines := bufio.NewScanner(f)
	for n := 1; lines.Scan(); n++ {
		line := strings.TrimSpace(lines.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		if !identity.ValidUserID(line) || identity.ValidPublicID(line) {
			return nil, fmt.Errorf("--exclude-file: line %d is not a user id (it takes Firebase uids, not handles or public ids)", n)
		}
		uids[line] = struct{}{}
	}
	if err := lines.Err(); err != nil {
		return nil, fmt.Errorf("--exclude-file: %w", err)
	}
	return uids, nil
}
