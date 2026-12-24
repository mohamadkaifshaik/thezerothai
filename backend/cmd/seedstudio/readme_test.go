package main

import (
	"bytes"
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
		"backups",
		"same local os user",
		"-secret-store=memory",
		".seedstudio",
		"gcloud auth application-default login",
		"web api key",
		"app check",
		"test app check",
		"clear stored app check debug token",
		"lock prod",
		"dry-run",
		"50",
		"row cap",
		"estimated api calls",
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
	if strings.Contains(lower, "write cap") || strings.Contains(lower, "50-write") {
		t.Errorf("README.md still mentions write cap instead of row cap")
	}
}

func TestTemplateAccountsDiscloseRunByDzerothTeam(t *testing.T) {
	raw, err := GenerateTemplateWorkbook()
	if err != nil {
		t.Fatalf("GenerateTemplateWorkbook: %v", err)
	}
	wb, err := ParseWorkbook(bytes.NewReader(raw))
	if err != nil {
		t.Fatalf("ParseWorkbook: %v", err)
	}
	if issues := ValidateWorkbook(wb, ""); countErrors(issues) > 0 {
		t.Fatalf("template workbook has validation errors: %+v", issues)
	}
	if len(wb.Accounts) != 20 {
		t.Fatalf("template accounts = %d, want 20", len(wb.Accounts))
	}
	for _, acc := range wb.Accounts {
		if !strings.Contains(acc.Bio, "Run by the Dzeroth team") {
			t.Errorf("account %s (@%s, %q) bio missing %q: %q", acc.AccountKey, acc.Handle, acc.DisplayName, "Run by the Dzeroth team", acc.Bio)
		}
		if acc.Location != "" {
			t.Errorf("topic account %s (@%s) should not invent a persona city location: %q", acc.AccountKey, acc.Handle, acc.Location)
		}
	}
	for _, banned := range []string{"Aarav Mehta", "Maya Krishnan", "Rohan Kulkarni", "Ananya Rao", "Ishita Chatterjee"} {
		for _, acc := range wb.Accounts {
			if strings.Contains(acc.DisplayName, banned) || strings.Contains(acc.Bio, banned) {
				t.Errorf("template still contains invented persona name %q in account %s", banned, acc.AccountKey)
			}
		}
	}
}
