package main

import (
	"bufio"
	"context"
	"encoding/csv"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/waitlist"
)

const waitlistUsage = `  opsctl waitlist counts --project P   (read-only: subscribers per platform)
  opsctl waitlist export --project P --store android|ios [--out FILE]   (read-only: CSV of subscribers still waiting
                          for that store's launch notice: email,platform,source,created_at)
  opsctl waitlist mark-notified --project P --store android|ios --in FILE [--dry-run]   (after sending the notice:
                          marks every email in FILE, a CSV from export or one address per line, as notified)
  opsctl waitlist remove --project P --email E   (unsubscribe / erasure request: deletes that email's entry)
`

type waitlistArgs struct {
	sub, project, store, out, in, email string
	dryRun                              bool
}

func parseWaitlistArgs(args []string, errOut io.Writer) (waitlistArgs, error) {
	var a waitlistArgs
	if len(args) == 0 || strings.HasPrefix(args[0], "-") {
		return a, errors.New("waitlist: missing subcommand (counts|export|mark-notified|remove)")
	}
	a.sub = args[0]
	fs := flag.NewFlagSet("waitlist "+a.sub, flag.ContinueOnError)
	fs.SetOutput(errOut)
	fs.StringVar(&a.project, "project", "", "GCP project id (required)")
	fs.StringVar(&a.store, "store", "", "export, mark-notified: android or ios")
	fs.StringVar(&a.out, "out", "", "export: write the CSV to this file instead of stdout")
	fs.StringVar(&a.in, "in", "", "mark-notified: the CSV from export, or one email per line")
	fs.StringVar(&a.email, "email", "", "remove: the email to delete")
	fs.BoolVar(&a.dryRun, "dry-run", false, "mark-notified: print how many emails would be marked, write nothing")
	if err := fs.Parse(args[1:]); err != nil {
		return a, err
	}
	if fs.NArg() > 0 {
		return a, fmt.Errorf("waitlist: unexpected argument %q", fs.Arg(0))
	}
	if a.project == "" {
		return a, errors.New("waitlist: --project is required")
	}
	needStore := a.sub == "export" || a.sub == "mark-notified"
	switch a.sub {
	case "counts", "export", "mark-notified", "remove":
	default:
		return a, fmt.Errorf("waitlist: unknown subcommand %q", a.sub)
	}
	if needStore {
		if p, ok := waitlist.ParsePlatform(a.store); !ok || p == waitlist.Both {
			return a, errors.New("waitlist: --store must be android or ios")
		}
	} else if a.store != "" {
		return a, errors.New("waitlist: --store is only for export and mark-notified")
	}
	if a.sub == "mark-notified" && a.in == "" {
		return a, errors.New("waitlist: mark-notified needs --in FILE")
	}
	if a.sub == "remove" && a.email == "" {
		return a, errors.New("waitlist: remove needs --email")
	}
	if a.dryRun && a.sub != "mark-notified" {
		return a, errors.New("waitlist: --dry-run is only for mark-notified")
	}
	return a, nil
}

func waitlistCommand(ctx context.Context, args []string, in io.Reader, out, errOut io.Writer, open opener, now func() time.Time) int {
	a, err := parseWaitlistArgs(args, errOut)
	if err != nil {
		if !errors.Is(err, flag.ErrHelp) {
			fmt.Fprintf(errOut, "%v\n", err)
		}
		fmt.Fprintf(errOut, "usage:\n%s", waitlistUsage)
		return 2
	}
	writes := (a.sub == "mark-notified" && !a.dryRun) || a.sub == "remove"
	if writes && isProd(a.project) && !confirmed(in, out, a.project) {
		fmt.Fprintln(errOut, "aborted: confirmation did not match")
		return 1
	}
	b, err := open(ctx, a.project)
	if err != nil {
		fmt.Fprintf(errOut, "open backends: %v\n", err)
		return 1
	}
	defer b.close()
	if b.waitlist == nil {
		fmt.Fprintln(errOut, "waitlist: no waitlist store configured")
		return 1
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	if err := runWaitlist(cctx, b.waitlist, a, out, now); err != nil {
		fmt.Fprintln(errOut, err)
		return 1
	}
	return 0
}

func runWaitlist(ctx context.Context, w waitlist.Admin, a waitlistArgs, out io.Writer, now func() time.Time) error {
	store, _ := waitlist.ParsePlatform(a.store)
	switch a.sub {
	case "counts":
		if sumStore, ok := w.(interface {
			Summary(context.Context) (waitlist.Summary, error)
		}); ok {
			s, err := sumStore.Summary(ctx)
			if err != nil {
				return err
			}
			c := s.Counts
			_, err = fmt.Fprintf(out, "android_only=%d\nios_only=%d\nboth=%d\ntotal=%d\npending_android=%d\npending_ios=%d\n",
				c[waitlist.Android], c[waitlist.IOS], c[waitlist.Both], c[waitlist.Android]+c[waitlist.IOS]+c[waitlist.Both], s.PendingAndroid, s.PendingIOS)
			return err
		}
		c, err := w.Counts(ctx)
		if err != nil {
			return err
		}
		pa, err := w.Pending(ctx, waitlist.Android)
		if err != nil {
			return fmt.Errorf("waitlist pending android: %w", err)
		}
		pi, err := w.Pending(ctx, waitlist.IOS)
		if err != nil {
			return fmt.Errorf("waitlist pending ios: %w", err)
		}
		_, err = fmt.Fprintf(out, "android_only=%d\nios_only=%d\nboth=%d\ntotal=%d\npending_android=%d\npending_ios=%d\n",
			c[waitlist.Android], c[waitlist.IOS], c[waitlist.Both], c[waitlist.Android]+c[waitlist.IOS]+c[waitlist.Both], len(pa), len(pi))
		return err
	case "export":
		entries, err := w.Pending(ctx, store)
		if err != nil {
			return err
		}
		dst := out
		if a.out != "" {
			f, err := os.OpenFile(a.out, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o600)
			if err != nil {
				return fmt.Errorf("export: %w (refusing to overwrite an existing file)", err)
			}
			defer f.Close()
			dst = f
		}
		cw := csv.NewWriter(dst)
		_ = cw.Write([]string{"email", "platform", "source", "created_at"})
		for _, e := range entries {
			_ = cw.Write([]string{csvEmail(e.Email), string(e.Platform), e.Source, e.CreatedAt.UTC().Format(time.RFC3339)})
		}
		cw.Flush()
		if err := cw.Error(); err != nil {
			return err
		}
		if a.out != "" {
			fmt.Fprintf(out, "exported %d %s subscriber(s) to %s\n", len(entries), store, a.out)
		}
		return nil
	case "mark-notified":
		emails, err := readEmails(a.in)
		if err != nil {
			return err
		}
		if a.dryRun {
			_, err = fmt.Fprintf(out, "dry run: %d email(s) in %s would be marked notified for %s\n", len(emails), a.in, store)
			return err
		}
		n, err := w.MarkNotified(ctx, store, emails, now().UTC())
		fmt.Fprintf(out, "audit: waitlist mark-notified project=%s store=%s at=%s read=%d marked=%d\n",
			a.project, store, now().UTC().Format(time.RFC3339), len(emails), n)
		return err
	case "remove":
		ok, err := w.Remove(ctx, a.email)
		if err != nil {
			return err
		}
		if !ok {
			_, err = fmt.Fprintln(out, "no waitlist entry for that email (nothing written)")
			return err
		}
		norm, _ := waitlist.NormalizeEmail(a.email)
		_, err = fmt.Fprintf(out, "audit: waitlist remove project=%s doc=%s at=%s\n", a.project, waitlist.DocID(norm), now().UTC().Format(time.RFC3339))
		return err
	}
	return fmt.Errorf("waitlist: unknown subcommand %q", a.sub)
}

// startsFormula reports whether a spreadsheet would read a cell holding s as a formula.
func startsFormula(s string) bool { return s != "" && strings.ContainsRune("=+-@", rune(s[0])) }

// csvEmail is an address as export writes it. The signup form is public and "=cmd|..." is a valid address, so one that a
// spreadsheet would run as a formula gets a leading apostrophe, which makes the cell text. readEmails takes it off again.
func csvEmail(email string) string {
	if startsFormula(email) {
		return "'" + email
	}
	return email
}

// readEmails takes the first column of each line (so the export CSV works as-is) and skips the header and blanks.
func readEmails(path string) ([]string, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	var out []string
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		field := strings.TrimSpace(strings.SplitN(sc.Text(), ",", 2)[0])
		field = strings.Trim(field, `"`)
		if field == "" || strings.EqualFold(field, "email") {
			continue
		}
		if rest, ok := strings.CutPrefix(field, "'"); ok && startsFormula(rest) {
			field = rest // csvEmail's apostrophe
		}
		out = append(out, field)
	}
	return out, sc.Err()
}
