package main

import (
	"bytes"
	"context"
	"errors"
	"strings"
	"testing"

	"cloud.google.com/go/firestore"
)

// Every project but the dev one (and a demo one on the emulator) is refused before a connection is opened, with --delete too.
func TestRun_RefusesOtherProjectsBeforeOpening(t *testing.T) {
	const emulator = "127.0.0.1:8080"
	for _, tc := range []struct {
		name, emulator string
		args           []string
	}{
		{"no project", "", nil},
		{"prod", "", []string{"--project", "dzeroth-prod"}},
		{"prod with delete", "", []string{"--project", "dzeroth-prod", "--delete", "--groups"}},
		{"prod on the emulator", emulator, []string{"--project", "dzeroth-prod"}},
		{"a name that only starts like dev", "", []string{"--project", "dzeroth-dev-2"}},
		{"a demo project without the emulator", "", []string{"--project", "demo-x"}},
		{"dev while the emulator is set", emulator, []string{"--project", devProject}},
		{"a stray argument", "", []string{"--project", devProject, "delete"}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			open := func(context.Context, string) (*firestore.Client, error) {
				t.Error("a connection was opened")
				return nil, errors.New("unreachable")
			}
			if err := run(context.Background(), tc.args, tc.emulator, strings.NewReader(""), &bytes.Buffer{}, open); err == nil {
				t.Fatal("want a refusal")
			}
		})
	}
	opened := ""
	open := func(_ context.Context, project string) (*firestore.Client, error) {
		opened = project
		return nil, errors.New("stop here")
	}
	_ = run(context.Background(), []string{"--project", devProject}, "", strings.NewReader(""), &bytes.Buffer{}, open)
	if opened != devProject {
		t.Fatalf("opened %q, want the dev project", opened)
	}
}
