package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestSeedStudioRunbookExistsAndDocumentsSafetyInvariants(t *testing.T) {
	raw, err := os.ReadFile("README.md")
	if err != nil {
		t.Fatalf("read backend/cmd/seedstudio/README.md: %v", err)
	}
	content := string(raw)
	lower := strings.ToLower(content)

	// Verify the relative link to the App Check runbook is present and resolves to a real file.
	const appCheckLink = "../../../docs/runbooks/seedstudio-app-check.md"
	if !strings.Contains(content, appCheckLink) {
		t.Errorf("README.md missing relative link %q", appCheckLink)
	}
	if _, err := os.Stat(filepath.Clean(appCheckLink)); err != nil {
		t.Errorf("linked App Check runbook %q does not exist: %v", appCheckLink, err)
	}

	requiredPhrases := []string{
		"127.0.0.1",
		"never be deployed",
		"#token=",
		"keychain",
		".seedstudio",
		"gcloud auth application-default login",
		"web api key",
		"app check",
		"test app check",
		"lock prod",
		"dry-run",
		"50",
		"schedulepost",
		"overdue",
		"7-day",
		"already published",
		"already scheduled",
		"set password",
		"never reset",
		"existing firebase",
	}
	for _, phrase := range requiredPhrases {
		if !strings.Contains(lower, phrase) {
			t.Errorf("README.md missing required safety/runbook topic %q", phrase)
		}
	}
}
