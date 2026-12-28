//go:build integration

package e2e

// Client rules (audit Phase E): the app never reads or writes Firestore or Storage itself; only the API does, through
// the Admin SDK, which bypasses security rules. firebase/firestore.rules and firebase/storage.rules are deny-all, and
// nothing tested that until now. These tests call the emulators' client REST APIs the way a client SDK would, with a
// signed-in user's ID token, and expect every read and write refused. `firebase emulators:exec` loads both rules files
// from firebase.json, so a rules change that opens anything fails here.
//
// Each refusal is checked against a control: the same object read with the emulator's admin credential, which
// bypasses the rules. A refusal that came from a missing document or bucket would make the control fail too, so a
// passing test means the rules said no.

import (
	"bytes"
	"context"
	"fmt"
	"io"
	"math/rand"
	"net/http"
	"net/url"
	"os"
	"strings"
	"testing"

	"cloud.google.com/go/firestore"
	"cloud.google.com/go/storage"
)

// emulatorProjectID is the project `make test-int` runs the emulators under (Makefile EMULATOR_PROJECT).
func emulatorProjectID() string {
	if p := os.Getenv("FIREBASE_PROJECT_ID"); p != "" {
		return p
	}
	return "demo-dzeroth-local"
}

// emulatorBaseURL turns an emulator host variable (host:port, with or without a scheme) into a base URL.
func emulatorBaseURL(host string) string {
	if strings.HasPrefix(host, "http://") || strings.HasPrefix(host, "https://") {
		return strings.TrimSuffix(host, "/")
	}
	return "http://" + host
}

type rulesCall struct {
	name   string
	method string
	url    string
	body   string
}

// doRulesCall sends c with the given Authorization header value ("" = no header) and returns the status and body.
func doRulesCall(t *testing.T, c rulesCall, authorization string) (int, string) {
	t.Helper()
	var body io.Reader
	if c.body != "" {
		body = strings.NewReader(c.body)
	}
	req, err := http.NewRequestWithContext(context.Background(), c.method, c.url, body)
	if err != nil {
		t.Fatalf("%s: build request: %v", c.name, err)
	}
	if c.body != "" {
		req.Header.Set("Content-Type", "application/json")
	}
	if authorization != "" {
		req.Header.Set("Authorization", authorization)
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("%s: %v", c.name, err)
	}
	defer resp.Body.Close()
	raw, _ := io.ReadAll(resp.Body)
	return resp.StatusCode, string(raw)
}

// expectRefused fails unless the call was refused by the rules: 403 (the emulators' PERMISSION_DENIED).
func expectRefused(t *testing.T, who string, c rulesCall, authorization string) {
	t.Helper()
	status, body := doRulesCall(t, c, authorization)
	if status != http.StatusForbidden {
		t.Errorf("%s %s: status %d, want 403 (refused by the rules): %s", who, c.name, status, body)
	}
}

// rulesCallers are the identities a client could call with: no token, an anonymous user and an email/password user.
func rulesCallers(t *testing.T) map[string]string {
	t.Helper()
	anonToken, _ := newAnonymousIDToken(t)
	pwToken, _ := newPasswordIDToken(t, fmt.Sprintf("rules-%d@example.test", rand.Int63()), "rules-test-password")
	return map[string]string{
		"no token":       "",
		"anonymous user": "Bearer " + anonToken,
		"password user":  "Bearer " + pwToken,
	}
}

func TestClientRules_FirestoreRefusesEveryClientCall(t *testing.T) {
	skipIfNoEmulators(t)
	ctx := context.Background()
	project := emulatorProjectID()
	fs, err := firestore.NewClient(ctx, project)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = fs.Close() })

	// Documents of the shapes the API keeps, written with the Admin SDK (rules do not apply to it).
	suffix := rand.Int63()
	uid := fmt.Sprintf("rules-user-%d", suffix)
	docs := []string{
		"users/" + uid,
		"users/" + uid + "/notifications/n1",
		"users/" + uid + "/private/secrets",
		// Location: the stored area and the consent log are the user's own and still never reachable by a client
		// (location audit Phase D).
		"users/" + uid + "/locationArea/current",
		"users/" + uid + "/locationConsents/c1",
		fmt.Sprintf("handles/rules%d", suffix),
		fmt.Sprintf("graph/%s", uid),
		fmt.Sprintf("posts/rules-post-%d", suffix),
		// Billing (Premium audit Phase D): the private binding, its reverse map and the verified snapshot are the
		// API's alone. A client that could read them would learn its private billing ID; one that could write them,
		// or users/{uid}.plusUntil below, could grant itself Plus or the blue tick.
		"billingCustomers/" + uid,
		fmt.Sprintf("billingCustomerOwners/rules-owner-%d", suffix),
		// Full Story (audit Phase D): community notes, their votes, the voters' standing and the device and network
		// claims are the API's alone. A client that could write them could publish a note or lift a mute; one that
		// could read the claims could learn who shares a device or network.
		fmt.Sprintf("stories/rules-story-%d", suffix),
		fmt.Sprintf("storyNodes/rules-node-%d", suffix),
		fmt.Sprintf("storyNodeVotes/rules-node-%d_%s", suffix, uid),
		"storyVoters/" + uid,
		fmt.Sprintf("storyVoteClaims/d_rules%d", suffix),
		// Contributor recognition: a client that could write these could give itself points, a tier or an audience; one that
		// could read the ledger could learn who wrote an anonymous note.
		fmt.Sprintf("storyRewardEvents/rules-node-%d_1", suffix),
		"storyContributors/" + uid,
		fmt.Sprintf("storyReadCounts/1_rules-story-%d_0", suffix),
	}
	for _, path := range docs {
		if _, err := fs.Doc(path).Set(ctx, map[string]any{"uid": uid, "note": "seeded by the rules test"}); err != nil {
			t.Fatalf("seed %s: %v", path, err)
		}
	}

	base := emulatorBaseURL(os.Getenv("FIRESTORE_EMULATOR_HOST")) + "/v1/projects/" + project + "/databases/(default)/documents"
	var calls []rulesCall
	for _, path := range docs {
		calls = append(calls,
			rulesCall{name: "get " + path, method: http.MethodGet, url: base + "/" + path},
			rulesCall{name: "update " + path, method: http.MethodPatch, url: base + "/" + path,
				body: `{"fields":{"note":{"stringValue":"written by a client"}}}`},
			rulesCall{name: "delete " + path, method: http.MethodDelete, url: base + "/" + path},
		)
	}
	calls = append(calls,
		rulesCall{name: "list users", method: http.MethodGet, url: base + "/users"},
		rulesCall{name: "create users doc", method: http.MethodPost, url: base + "/users?documentId=" + url.QueryEscape(fmt.Sprintf("rules-new-%d", suffix)),
			body: `{"fields":{"handle":{"stringValue":"squatter"}}}`},
		rulesCall{name: "query handles", method: http.MethodPost, url: base + ":runQuery",
			body: `{"structuredQuery":{"from":[{"collectionId":"handles"}],"limit":5}}`},
		rulesCall{name: "query users across collections", method: http.MethodPost, url: base + ":runQuery",
			body: `{"structuredQuery":{"from":[{"collectionId":"users","allDescendants":true}],"limit":5}}`},
		rulesCall{name: "query every stored area", method: http.MethodPost, url: base + ":runQuery",
			body: `{"structuredQuery":{"from":[{"collectionId":"locationArea","allDescendants":true}],"limit":5}}`},
		rulesCall{name: "query every location consent", method: http.MethodPost, url: base + ":runQuery",
			body: `{"structuredQuery":{"from":[{"collectionId":"locationConsents","allDescendants":true}],"limit":5}}`},
		rulesCall{name: "grant yourself Plus (users plusUntil)", method: http.MethodPatch,
			url:  base + "/users/" + uid + "?updateMask.fieldPaths=plusUntil",
			body: `{"fields":{"plusUntil":{"timestampValue":"2099-01-01T00:00:00Z"}}}`},
		rulesCall{name: "create a billing binding", method: http.MethodPost,
			url:  base + "/billingCustomers?documentId=" + url.QueryEscape(fmt.Sprintf("rules-forged-%d", suffix)),
			body: `{"fields":{"uid":{"stringValue":"forged"},"accessTier":{"stringValue":"plus"}}}`},
		rulesCall{name: "query billing bindings", method: http.MethodPost, url: base + ":runQuery",
			body: `{"structuredQuery":{"from":[{"collectionId":"billingCustomers"}],"limit":5}}`},
		rulesCall{name: "publish a note (storyNodes status)", method: http.MethodPatch,
			url:  fmt.Sprintf("%s/storyNodes/rules-node-%d?updateMask.fieldPaths=status", base, suffix),
			body: `{"fields":{"status":{"stringValue":"published"}}}`},
		rulesCall{name: "create a story", method: http.MethodPost,
			url:  base + "/stories?documentId=" + url.QueryEscape(fmt.Sprintf("rules-forged-story-%d", suffix)),
			body: `{"fields":{"status":{"stringValue":"verified"}}}`},
		rulesCall{name: "query every vote claim", method: http.MethodPost, url: base + ":runQuery",
			body: `{"structuredQuery":{"from":[{"collectionId":"storyVoteClaims"}],"limit":5}}`},
		rulesCall{name: "query every note vote", method: http.MethodPost, url: base + ":runQuery",
			body: `{"structuredQuery":{"from":[{"collectionId":"storyNodeVotes"}],"limit":5}}`},
		rulesCall{name: "query the context point ledger", method: http.MethodPost, url: base + ":runQuery",
			body: `{"structuredQuery":{"from":[{"collectionId":"storyRewardEvents"}],"limit":5}}`},
		rulesCall{name: "create location consent", method: http.MethodPost,
			url:  base + "/users/" + uid + "/locationConsents?documentId=" + url.QueryEscape(fmt.Sprintf("forged-%d", suffix)),
			body: `{"fields":{"purpose":{"stringValue":"plans_nearby"},"action":{"stringValue":"grant"}}}`},
	)

	// Control: the admin credential reads every seeded document, so a 403 below is the rules, not a missing doc.
	for _, path := range docs {
		c := rulesCall{name: "admin get " + path, method: http.MethodGet, url: base + "/" + path}
		if status, body := doRulesCall(t, c, "Bearer owner"); status != http.StatusOK {
			t.Fatalf("%s: status %d, want 200: %s", c.name, status, body)
		}
	}

	for who, authorization := range rulesCallers(t) {
		for _, c := range calls {
			expectRefused(t, who, c, authorization)
		}
	}

	// Nothing a refused write tried reached the data.
	for _, path := range docs {
		snap, err := fs.Doc(path).Get(ctx)
		if err != nil {
			t.Fatalf("%s after the refused calls: %v", path, err)
		}
		if note, _ := snap.DataAt("note"); note != "seeded by the rules test" {
			t.Errorf("%s: note = %v, a client write got through", path, note)
		}
	}
}

func TestClientRules_StorageRefusesEveryClientCall(t *testing.T) {
	skipIfNoEmulators(t)
	if os.Getenv("STORAGE_EMULATOR_HOST") == "" {
		t.Skip("STORAGE_EMULATOR_HOST not set; run via `make test-int`")
	}
	ctx := context.Background()
	sc, err := storage.NewClient(ctx)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = sc.Close() })

	// Objects of the shapes the API keeps: an account export and public media. Written through the GCS API, which
	// the emulator serves as an admin (no rules).
	suffix := rand.Int63()
	bucket := fmt.Sprintf("demo-rules-%d", suffix)
	objects := []string{
		fmt.Sprintf("exports/rules-user-%d/export.json", suffix),
		fmt.Sprintf("m/%019d.webp", suffix),
	}
	for _, name := range objects {
		w := sc.Bucket(bucket).Object(name).NewWriter(ctx)
		if _, err := io.WriteString(w, `{"seeded":"by the rules test"}`); err != nil {
			t.Fatalf("seed %s: %v", name, err)
		}
		if err := w.Close(); err != nil {
			t.Fatalf("seed %s: %v", name, err)
		}
	}

	base := emulatorBaseURL(os.Getenv("STORAGE_EMULATOR_HOST")) + "/v0/b/" + bucket + "/o"
	var calls []rulesCall
	for _, name := range objects {
		obj := base + "/" + url.PathEscape(name)
		calls = append(calls,
			rulesCall{name: "read " + name, method: http.MethodGet, url: obj + "?alt=media"},
			rulesCall{name: "metadata " + name, method: http.MethodGet, url: obj},
			rulesCall{name: "delete " + name, method: http.MethodDelete, url: obj},
		)
	}
	calls = append(calls,
		rulesCall{name: "list", method: http.MethodGet, url: base},
		rulesCall{name: "upload", method: http.MethodPost, url: base + "?uploadType=media&name=" + url.QueryEscape(fmt.Sprintf("m/new-%d.webp", suffix)),
			body: `{"written":"by a client"}`},
	)

	// Control: the same objects through the GCS API (admin), so a 403 below is the rules, not a missing object.
	for _, name := range objects {
		r, err := sc.Bucket(bucket).Object(name).NewReader(ctx)
		if err != nil {
			t.Fatalf("admin read %s: %v", name, err)
		}
		_ = r.Close()
	}

	for who, authorization := range rulesCallers(t) {
		// The Firebase Storage client sends its ID token as "Firebase <token>".
		authorization = strings.Replace(authorization, "Bearer ", "Firebase ", 1)
		for _, c := range calls {
			expectRefused(t, who, c, authorization)
		}
	}

	for _, name := range objects {
		r, err := sc.Bucket(bucket).Object(name).NewReader(ctx)
		if err != nil {
			t.Errorf("%s after the refused calls: %v (a client delete got through)", name, err)
			continue
		}
		var buf bytes.Buffer
		_, _ = io.Copy(&buf, r)
		_ = r.Close()
		if !strings.Contains(buf.String(), "seeded") {
			t.Errorf("%s changed: %q", name, buf.String())
		}
	}
	it := sc.Bucket(bucket).Objects(ctx, &storage.Query{Prefix: "m/new-"})
	if attrs, err := it.Next(); err == nil {
		t.Errorf("a client upload got through: %s", attrs.Name)
	}
}
