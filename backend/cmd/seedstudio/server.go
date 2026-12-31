package main

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"embed"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net"
	"net/http"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	"connectrpc.com/connect"

	mediav1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1"
)

//go:embed web/*
var webAssets embed.FS

// sessionTokenHeader carries the per-run bearer token printed once in the launch URL fragment.
const sessionTokenHeader = "X-SeedStudio-Token" //nolint:gosec // G101: HTTP header name, not a credential

// prodPlanTTL bounds how long a confirmed dry-run sync plan token stays valid before requiring a fresh plan.
const prodPlanTTL = 10 * time.Minute

func generateSessionToken() string {
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		panic(fmt.Sprintf("seedstudio: generate session token: %v", err))
	}
	return base64.RawURLEncoding.EncodeToString(buf)
}

// keyedLock serializes concurrent requests sharing one (env, kind, clientId) key.
type keyedLock struct {
	mu   sync.Mutex
	refs int
}

// pendingSyncPlan binds a single-use prod sync confirmation token to one workbook, environment, and option set.
type pendingSyncPlan struct {
	token     string
	env       EnvName
	projectID string
	wb        *Workbook
	optsHash  string
	expiresAt time.Time
}

// Server hosts the local-only Admin Dashboard API and embedded web UI.
type Server struct {
	vault            *Vault
	auth             *AuthManager
	queue            *DripQueue
	runner           *Runner
	sessionToken     string
	ephemeralSecrets bool
	startedAt        time.Time

	mu            sync.RWMutex
	prodConfirmed string // project ID typed by founder to unlock prod writes
	lastExcelRaw  []byte
	lastWorkbook  *Workbook
	lastIssues    []ValidationIssue
	pendingPlan   *pendingSyncPlan             // single-use plan token required before a real prod sync
	job           *syncJob                     // the latest Excel sync, running or finished
	mediaUploads  map[string]uploadedMediaMeta // mediaID -> Quick Composer upload timestamp + GIF flag

	composeMu    sync.Mutex
	composeLocks map[string]*keyedLock
}

func NewServer(vault *Vault, auth *AuthManager, queue *DripQueue, runner *Runner) *Server {
	return &Server{
		vault:        vault,
		auth:         auth,
		queue:        queue,
		runner:       runner,
		sessionToken: generateSessionToken(),
		startedAt:    time.Now().UTC(),
		mediaUploads: map[string]uploadedMediaMeta{},
		composeLocks: map[string]*keyedLock{},
	}
}

// SetEphemeralSecretStore marks this server as running with an ephemeral in-memory secret store
// (-secret-store=memory), which disables switching to, unlocking, or writing to production.
func (s *Server) SetEphemeralSecretStore(ephemeral bool) {
	s.ephemeralSecrets = ephemeral
}

// SessionToken returns the random per-run token required in X-SeedStudio-Token on every /api/* call.
func (s *Server) SessionToken() string {
	return s.sessionToken
}

// lockCompose serializes concurrent in-flight Quick Composer requests sharing the same (env, kind, clientId)
// so a double-click cannot race past the vault check before the first call records its published/scheduled ID.
func (s *Server) lockCompose(env EnvName, kind, clientID string) func() {
	if clientID == "" {
		return func() {}
	}
	key := string(env) + "|" + kind + "|" + clientID
	s.composeMu.Lock()
	if s.composeLocks == nil {
		s.composeLocks = map[string]*keyedLock{}
	}
	kl := s.composeLocks[key]
	if kl == nil {
		kl = &keyedLock{}
		s.composeLocks[key] = kl
	}
	kl.refs++
	s.composeMu.Unlock()

	kl.mu.Lock()
	return func() {
		kl.mu.Unlock()
		s.composeMu.Lock()
		kl.refs--
		if kl.refs == 0 {
			delete(s.composeLocks, key)
		}
		s.composeMu.Unlock()
	}
}

func (s *Server) Handler() http.Handler {
	mux := http.NewServeMux()

	mux.HandleFunc("GET /api/state", s.handleState)
	mux.HandleFunc("POST /api/env", s.handleSetEnv)
	mux.HandleFunc("POST /api/prod/confirm", s.handleConfirmProd)
	mux.HandleFunc("POST /api/prod/lock", s.handleLockProd)
	mux.HandleFunc("POST /api/appcheck/test", s.handleTestAppCheck)
	mux.HandleFunc("GET /api/dev/allowlist", s.handleDevAllowlist)

	mux.HandleFunc("GET /api/template", s.handleDownloadTemplate)
	mux.HandleFunc("POST /api/excel/upload", s.handleExcelUpload)
	mux.HandleFunc("POST /api/excel/sync/plan", s.handleExcelSyncPlan)
	mux.HandleFunc("POST /api/excel/sync", s.handleExcelSync)
	mux.HandleFunc("GET /api/excel/sync/status", s.handleSyncStatus)
	mux.HandleFunc("POST /api/excel/sync/cancel", s.handleSyncCancel)
	mux.HandleFunc("GET /api/excel/export", s.handleExcelExport)

	// Dev/emulator reset: delete every account Seed Studio created there (never prod).
	mux.HandleFunc("GET /api/reset/preview", s.handleResetPreview)
	mux.HandleFunc("POST /api/reset", s.handleReset)

	mux.HandleFunc("GET /api/accounts", s.handleListAccounts)
	mux.HandleFunc("POST /api/accounts/pause", s.handlePauseAccount)
	// Daily use in the app: an account's sign-in details, and its password set in Firebase and the vault together.
	mux.HandleFunc("POST /api/accounts/signin", s.handleSignInDetails)
	mux.HandleFunc("POST /api/accounts/password", s.handleSetPassword)

	// Direct daily publishing (Quick Composer): media/video/cover upload + post + article.
	mux.HandleFunc("POST /api/media/upload", s.handleQuickMediaUpload)
	mux.HandleFunc("POST /api/compose/post", s.handleQuickPost)
	mux.HandleFunc("POST /api/compose/article", s.handleQuickArticle)

	// Drip queue management.
	mux.HandleFunc("GET /api/queue", s.handleListQueue)
	mux.HandleFunc("POST /api/queue/toggle", s.handleToggleQueue)
	mux.HandleFunc("POST /api/queue/run", s.handleRunQueueItem)
	mux.HandleFunc("POST /api/queue/retry", s.handleRetryQueueItem)
	mux.HandleFunc("POST /api/queue/cancel", s.handleCancelQueueItem)

	sub, _ := fs.Sub(webAssets, "web")
	mux.Handle("/", http.FileServer(http.FS(sub)))
	return localOnly(s.requireSessionToken(mux))
}

// requireSessionToken enforces the per-run session token on every /api/* endpoint using constant-time comparison.
// Static UI assets (/, /app.js, /styles.css) stay open so the browser can load the page and read #token=... from the launch URL.
func (s *Server) requireSessionToken(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if strings.HasPrefix(r.URL.Path, "/api/") {
			got := r.Header.Get(sessionTokenHeader)
			if len(s.sessionToken) == 0 || subtle.ConstantTimeCompare([]byte(got), []byte(s.sessionToken)) != 1 {
				writeJSON(w, http.StatusUnauthorized, map[string]any{
					"error": "Missing or invalid session token. Open Seed Studio via the launch URL printed in your terminal.",
				})
				return
			}
		}
		next.ServeHTTP(w, r)
	})
}

// localOnly guards the dashboard against other websites open in the founder's browser. Binding to 127.0.0.1
// is not enough on its own: a page can send cross-site POSTs to localhost (CSRF), and DNS rebinding lets a
// page read and write the API under its own host name. So every request must name a loopback host, and
// state-changing requests must come from the dashboard itself (Go's CrossOriginProtection checks
// Sec-Fetch-Site / Origin).
func localOnly(next http.Handler) http.Handler {
	protected := http.NewCrossOriginProtection().Handler(next)
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !isLoopbackHost(r.Host) {
			http.Error(w, "seedstudio only answers requests to localhost or 127.0.0.1", http.StatusForbidden)
			return
		}
		protected.ServeHTTP(w, r)
	})
}

// isLoopbackHost reports whether a request's Host header (with or without a port) names this machine.
func isLoopbackHost(hostport string) bool {
	host := hostport
	if h, _, err := net.SplitHostPort(hostport); err == nil {
		host = h
	}
	host = strings.TrimSuffix(strings.TrimPrefix(host, "["), "]")
	if strings.EqualFold(host, "localhost") {
		return true
	}
	ip := net.ParseIP(host)
	return ip != nil && ip.IsLoopback()
}

// requireWriteUnlocked is the prod lock of a write to the active environment. It returns the profile it checked, so the
// handler writes with exactly that one even if the environment is switched while it runs.
func (s *Server) requireWriteUnlocked(w http.ResponseWriter) (EnvProfile, bool) {
	prof := s.vault.ActiveProfile()
	return prof, s.requireWriteUnlockedFor(w, prof)
}

// rejectEphemeralProd refuses production operations when running with -secret-store=memory.
func (s *Server) rejectEphemeralProd(w http.ResponseWriter) bool {
	if !s.ephemeralSecrets {
		return false
	}
	writeJSON(w, http.StatusForbidden, map[string]any{
		"error": "Production is disabled when running with -secret-store=memory. Restart Seed Studio with the default OS keychain (-secret-store=os) to use prod.",
	})
	return true
}

// requireWriteUnlockedFor is the prod lock of a write to prof, whichever environment is active: a prod profile is
// writable only once the founder typed its project ID in this session, and another profile never while it points at prod.
// Otherwise it writes the 403 and returns false.
func (s *Server) requireWriteUnlockedFor(w http.ResponseWriter, prof EnvProfile) bool {
	if prof.Name != EnvProd {
		if reason := s.pointsAtProd(prof); reason != "" {
			writeJSON(w, http.StatusForbidden, map[string]any{"error": reason})
			return false
		}
		return true
	}
	if s.rejectEphemeralProd(w) {
		return false
	}
	if !s.prodUnlocked(prof) {
		writeJSON(w, http.StatusForbidden, map[string]any{
			"error": fmt.Sprintf("Production writes are locked. Confirm project ID %q in the Environment bar first.", prof.ProjectID),
		})
		return false
	}
	return true
}

// prodUnlocked reports whether prod writes to prof are unlocked: the confirmed project ID is prof's (and not empty).
func (s *Server) prodUnlocked(prof EnvProfile) bool {
	if s.ephemeralSecrets {
		return false
	}
	s.mu.RLock()
	defer s.mu.RUnlock()
	return prof.ProjectID != "" && s.prodConfirmed == prof.ProjectID
}

// publicEnvProfile is the redacted shape returned by GET /api/state (never includes WebAPIKey or AppCheckDebugToken).
type publicEnvProfile struct {
	Name                  EnvName `json:"name"`
	APIURL                string  `json:"apiUrl"`
	ProjectID             string  `json:"projectId"`
	HasWebAPIKey          bool    `json:"hasWebApiKey"`
	AppCheckAppID         string  `json:"appCheckAppId,omitempty"`
	HasAppCheckDebugToken bool    `json:"hasAppCheckDebugToken"`
	AuthEmulatorURL       string  `json:"authEmulatorUrl,omitempty"`
	ClientHeader          string  `json:"clientHeader"`
	PaceMillis            int     `json:"paceMillis"`
}

func (s *Server) handleState(w http.ResponseWriter, r *http.Request) {
	active, profiles, mediaRoot := s.vault.Profiles()
	paused, allItems := s.queue.Snapshot("")
	prodOK := s.prodUnlocked(profiles[EnvProd])
	s.mu.RLock()
	hasWB := s.lastWorkbook != nil
	s.mu.RUnlock()

	publicProfiles := make(map[EnvName]publicEnvProfile, len(profiles))
	for name, p := range profiles {
		publicProfiles[name] = publicEnvProfile{
			Name:                  p.Name,
			APIURL:                p.APIURL,
			ProjectID:             p.ProjectID,
			HasWebAPIKey:          strings.TrimSpace(p.WebAPIKey) != "",
			AppCheckAppID:         p.AppCheckAppID,
			HasAppCheckDebugToken: strings.TrimSpace(p.AppCheckDebugToken) != "",
			AuthEmulatorURL:       p.AuthEmulatorURL,
			ClientHeader:          p.ClientHeader,
			PaceMillis:            p.PaceMillis,
		}
	}

	pendingCount := 0
	for _, it := range allItems {
		if it.Env == active && it.Status == "pending" {
			pendingCount++
		}
	}
	now := time.Now().UTC()
	overdueQueue, expiringMedia := s.collectQueueAlerts(allItems, active, prodOK, paused, now)

	writeJSON(w, http.StatusOK, map[string]any{
		"activeEnv":     active,
		"profiles":      publicProfiles,
		"mediaRootDir":  mediaRoot,
		"prodUnlocked":  prodOK,
		"stats":         s.vault.Stats(active),
		"communities":   s.vault.CommunitiesMap(active),
		"queuePaused":   paused,
		"queuePending":  pendingCount,
		"overdueQueue":  overdueQueue,
		"expiringMedia": expiringMedia,
		"workbookReady": hasWB,
	})
}

// setEnvProfileInput accepts optional secret values from POST /api/env (unlike EnvProfile, whose secret fields are json:"-").
type setEnvProfileInput struct {
	Name                    EnvName `json:"name"`
	APIURL                  string  `json:"apiUrl"`
	ProjectID               string  `json:"projectId"`
	WebAPIKey               string  `json:"webApiKey"`
	AppCheckAppID           string  `json:"appCheckAppId"`
	AppCheckDebugToken      string  `json:"appCheckDebugToken"`
	ClearAppCheckDebugToken bool    `json:"clearAppCheckDebugToken,omitempty"`
	AuthEmulatorURL         string  `json:"authEmulatorUrl"`
	ClientHeader            string  `json:"clientHeader"`
	PaceMillis              int     `json:"paceMillis"`
}

func (s *Server) handleSetEnv(w http.ResponseWriter, r *http.Request) {
	var body struct {
		ActiveEnv    EnvName             `json:"activeEnv"`
		Profile      *setEnvProfileInput `json:"profile"`
		MediaRootDir string              `json:"mediaRootDir"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	if body.ActiveEnv == EnvProd || (body.Profile != nil && body.Profile.Name == EnvProd) {
		if s.rejectEphemeralProd(w) {
			return
		}
	}
	var prof *EnvProfile
	clearDebugEnv := EnvName("")
	if body.Profile != nil {
		if body.Profile.ClearAppCheckDebugToken && strings.TrimSpace(body.Profile.AppCheckDebugToken) != "" {
			writeJSON(w, http.StatusBadRequest, map[string]any{"error": "cannot set and clear appCheckDebugToken in the same request"})
			return
		}
		p := EnvProfile{
			Name:               body.Profile.Name,
			APIURL:             body.Profile.APIURL,
			ProjectID:          body.Profile.ProjectID,
			WebAPIKey:          body.Profile.WebAPIKey,
			AppCheckAppID:      body.Profile.AppCheckAppID,
			AppCheckDebugToken: body.Profile.AppCheckDebugToken,
			AuthEmulatorURL:    body.Profile.AuthEmulatorURL,
			ClientHeader:       body.Profile.ClientHeader,
			PaceMillis:         body.Profile.PaceMillis,
		}
		if body.Profile.ClearAppCheckDebugToken {
			p.AppCheckDebugToken = ""
			clearDebugEnv = body.Profile.Name
		}
		prof = &p
	}
	if err := s.vault.SetEnv(body.ActiveEnv, prof, body.MediaRootDir); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	if clearDebugEnv != "" {
		if err := s.vault.ClearAppCheckDebugToken(clearDebugEnv); err != nil {
			writeJSON(w, http.StatusInternalServerError, map[string]any{"error": err.Error()})
			return
		}
	}
	// Reset prod unlock whenever switching environments, drop any pending sync plan,
	// and clear cached App Check JWT so rotated or cleared debug tokens take effect immediately.
	s.mu.Lock()
	if body.ActiveEnv != "" && body.ActiveEnv != EnvProd {
		s.prodConfirmed = ""
	}
	s.pendingPlan = nil
	s.mu.Unlock()
	if s.auth != nil {
		s.auth.ClearAppCheckCache()
	}
	s.handleState(w, r)
}

func (s *Server) handleConfirmProd(w http.ResponseWriter, r *http.Request) {
	if s.rejectEphemeralProd(w) {
		return
	}
	var body struct {
		ProjectID string `json:"projectId"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	_, profiles, _ := s.vault.Profiles()
	expected := profiles[EnvProd].ProjectID
	if strings.TrimSpace(body.ProjectID) != expected || expected == "" {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": fmt.Sprintf("Project ID mismatch (expected %q)", expected)})
		return
	}
	s.mu.Lock()
	s.prodConfirmed = expected
	s.pendingPlan = nil
	s.mu.Unlock()
	writeJSON(w, http.StatusOK, map[string]any{"prodUnlocked": true})
}

func (s *Server) handleLockProd(w http.ResponseWriter, r *http.Request) {
	s.mu.Lock()
	s.prodConfirmed = ""
	s.pendingPlan = nil
	s.mu.Unlock()
	writeJSON(w, http.StatusOK, map[string]any{"prodUnlocked": false})
}

func (s *Server) handleTestAppCheck(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Env EnvName `json:"env"`
	}
	if r.Body != nil {
		_ = json.NewDecoder(r.Body).Decode(&body)
	}
	active, profiles, _ := s.vault.Profiles()
	target := body.Env
	if target == "" {
		target = active
	}
	prof, ok := profiles[target]
	if !ok {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": fmt.Sprintf("unknown environment %q", target)})
		return
	}
	res, err := s.auth.TestAppCheck(r.Context(), prof)
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":            true,
		"env":           res.Env,
		"projectId":     res.ProjectID,
		"appCheckAppId": res.AppCheckAppID,
		"expiresAt":     res.ExpiresAt.UTC().Format(time.RFC3339),
		"ttl":           res.TTL,
	})
}

func (s *Server) handleDevAllowlist(w http.ResponseWriter, r *http.Request) {
	env := EnvName(r.URL.Query().Get("env"))
	if env == "" {
		env = s.vault.ActiveEnv()
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"env":     env,
		"snippet": s.vault.DevAllowlistSnippet(env),
	})
}

func (s *Server) handleDownloadTemplate(w http.ResponseWriter, r *http.Request) {
	data, err := GenerateTemplateWorkbook()
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]any{"error": err.Error()})
		return
	}
	w.Header().Set("Content-Type", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
	w.Header().Set("Content-Disposition", `attachment; filename="dzeroth-seed-template.xlsx"`)
	_, _ = w.Write(data)
}

func (s *Server) handleExcelUpload(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, 33<<20)
	if err := r.ParseMultipartForm(32 << 20); err != nil { //nolint:gosec // G120: body capped by MaxBytesReader above
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": "invalid multipart form: " + err.Error()})
		return
	}
	file, _, err := r.FormFile("file")
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": "missing file field"})
		return
	}
	defer file.Close()
	raw, err := io.ReadAll(file)
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	wb, err := ParseWorkbook(bytes.NewReader(raw))
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	mediaRoot := strings.TrimSpace(r.FormValue("mediaRootDir"))
	if mediaRoot == "" {
		_, _, mediaRoot = s.vault.Profiles()
	}
	issues := ValidateWorkbook(wb, mediaRoot)

	s.mu.Lock()
	s.lastExcelRaw = raw
	s.lastWorkbook = wb
	s.lastIssues = issues
	s.pendingPlan = nil
	s.mu.Unlock()

	writeJSON(w, http.StatusOK, map[string]any{
		"counts": map[string]int{
			"accounts":     len(wb.Accounts),
			"communities":  len(wb.Communities),
			"lists":        len(wb.Lists),
			"posts":        len(wb.Posts),
			"articles":     len(wb.Articles),
			"interactions": len(wb.Interactions),
		},
		"issues": issues,
	})
}

// resolveSyncMaxRows enforces the default per-run row cap (50) and requires typing the new cap number
// in MaxRowsConfirm whenever raising the cap above DefaultMaxRows.
func resolveSyncMaxRows(opts SyncOptions) (int, error) {
	if opts.MaxRows < 0 {
		return 0, fmt.Errorf("maxRows must be positive")
	}
	if opts.MaxRows == 0 {
		return DefaultMaxRows, nil
	}
	if opts.MaxRows > DefaultMaxRows {
		want := strconv.Itoa(opts.MaxRows)
		if strings.TrimSpace(opts.MaxRowsConfirm) != want {
			return 0, fmt.Errorf("raising the per-run row cap above %d requires typing %q to confirm", DefaultMaxRows, want)
		}
	}
	return opts.MaxRows, nil
}

func canonicalSyncOptsHash(opts SyncOptions, maxRows int) string {
	raw := fmt.Sprintf("%t|%t|%t|%t|%t|%t|%t|%s|%d",
		opts.Accounts,
		opts.Communities,
		opts.Lists,
		opts.Posts,
		opts.Articles,
		opts.Interactions,
		opts.OverwriteProfiles,
		strings.TrimSpace(opts.MediaRootDir),
		maxRows,
	)
	sum := sha256.Sum256([]byte(raw))
	return hex.EncodeToString(sum[:])
}

func (s *Server) handleExcelSyncPlan(w http.ResponseWriter, r *http.Request) {
	var opts SyncOptions
	if err := json.NewDecoder(r.Body).Decode(&opts); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	prof := s.vault.ActiveProfile()
	if !s.requireWriteUnlockedFor(w, prof) {
		return
	}
	maxRows, err := resolveSyncMaxRows(opts)
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	opts.MaxRows = maxRows

	s.mu.RLock()
	wb := s.lastWorkbook
	issues := s.lastIssues
	s.mu.RUnlock()
	if wb == nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": "Upload an Excel (.xlsx) workbook first."})
		return
	}
	if n := countErrors(issues); n > 0 {
		writeJSON(w, http.StatusBadRequest, map[string]any{
			"error":  fmt.Sprintf("The workbook has %d validation error(s). Fix them in Excel and upload it again before syncing.", n),
			"issues": issues,
		})
		return
	}

	plan := s.runner.PlanSync(prof, wb, opts)
	tok := generateSessionToken()
	plan.Token = tok

	s.mu.Lock()
	s.pendingPlan = &pendingSyncPlan{
		token:     tok,
		env:       prof.Name,
		projectID: prof.ProjectID,
		wb:        wb,
		optsHash:  canonicalSyncOptsHash(opts, maxRows),
		expiresAt: time.Now().Add(prodPlanTTL),
	}
	s.mu.Unlock()

	writeJSON(w, http.StatusOK, plan)
}

func (s *Server) verifyAndConsumeProdPlan(prof EnvProfile, wb *Workbook, optsHash, token string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	p := s.pendingPlan
	if p == nil || token == "" || subtle.ConstantTimeCompare([]byte(token), []byte(p.token)) != 1 {
		return fmt.Errorf("production sync requires confirming a dry-run plan first")
	}
	if time.Now().After(p.expiresAt) {
		s.pendingPlan = nil
		return fmt.Errorf("production sync plan expired; review a fresh dry-run summary first")
	}
	if p.env != prof.Name || p.projectID != prof.ProjectID || p.wb != wb || p.optsHash != optsHash {
		return fmt.Errorf("sync options or workbook changed since the plan was reviewed; confirm a fresh dry-run summary")
	}
	// Single-use token: consume once verified.
	s.pendingPlan = nil
	return nil
}

func (s *Server) handleExcelSync(w http.ResponseWriter, r *http.Request) {
	var opts SyncOptions
	if err := json.NewDecoder(r.Body).Decode(&opts); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	prof := s.vault.ActiveProfile()
	if !opts.DryRun && !s.requireWriteUnlockedFor(w, prof) {
		return
	}
	maxRows, err := resolveSyncMaxRows(opts)
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	opts.MaxRows = maxRows

	s.mu.RLock()
	wb := s.lastWorkbook
	raw := s.lastExcelRaw
	issues := s.lastIssues
	busy := s.job != nil && s.job.running()
	s.mu.RUnlock()
	if wb == nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": "Upload an Excel (.xlsx) workbook first."})
		return
	}
	// A real sync never runs a workbook that failed validation: a bad row would be half-applied to the environment.
	// Dry runs still go through so the founder can preview the rest.
	if n := countErrors(issues); n > 0 && !opts.DryRun {
		writeJSON(w, http.StatusBadRequest, map[string]any{
			"error":  fmt.Sprintf("The workbook has %d validation error(s). Fix them in Excel and upload it again before syncing.", n),
			"issues": issues,
		})
		return
	}
	if busy {
		writeJSON(w, http.StatusConflict, map[string]any{"error": "a sync or reset is already running; wait for it or cancel it first"})
		return
	}
	if !opts.DryRun && prof.Name == EnvProd {
		optsHash := canonicalSyncOptsHash(opts, maxRows)
		if err := s.verifyAndConsumeProdPlan(prof, wb, optsHash, opts.PlanToken); err != nil {
			writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
			return
		}
	}

	// The sync runs in the background (a big workbook with media can take many minutes); the dashboard polls
	// /api/excel/sync/status for its events.
	job, err := s.startSyncJob(prof, wb, raw, opts)
	if err != nil {
		writeJSON(w, http.StatusConflict, map[string]any{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusAccepted, job.snapshot(0))
}

func (s *Server) handleExcelExport(w http.ResponseWriter, r *http.Request) {
	s.mu.RLock()
	raw := s.lastExcelRaw
	s.mu.RUnlock()
	if len(raw) == 0 {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": "No uploaded workbook to export."})
		return
	}
	w.Header().Set("Content-Type", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
	w.Header().Set("Content-Disposition", fmt.Sprintf(`attachment; filename="dzeroth-seed-%s-synced.xlsx"`, s.vault.ActiveEnv()))
	_, _ = w.Write(raw)
}

func (s *Server) handleListAccounts(w http.ResponseWriter, r *http.Request) {
	active := s.vault.ActiveEnv()
	writeJSON(w, http.StatusOK, map[string]any{
		"env":      active,
		"accounts": s.vault.ListAccounts(active),
	})
}

func (s *Server) handlePauseAccount(w http.ResponseWriter, r *http.Request) {
	var body struct {
		AccountKey string `json:"accountKey"`
		Paused     bool   `json:"paused"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	if err := s.vault.SetAccountPaused(s.vault.ActiveEnv(), body.AccountKey, body.Paused); err != nil {
		writeJSON(w, http.StatusNotFound, map[string]any{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

// handleQuickMediaUpload lets the user drag-and-drop any photo, GIF, or MP4 video right in the dashboard
// for the chosen persona and immediately get back a READY Dzeroth media_id.
func (s *Server) handleQuickMediaUpload(w http.ResponseWriter, r *http.Request) {
	prof, ok := s.requireWriteUnlocked(w)
	if !ok {
		return
	}
	r.Body = http.MaxBytesReader(w, r.Body, 101<<20)
	if err := r.ParseMultipartForm(100 << 20); err != nil { //nolint:gosec // G120: body capped by MaxBytesReader above
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": "upload parse error: " + err.Error()})
		return
	}
	accountKey := strings.TrimSpace(r.FormValue("accountKey"))
	if accountKey == "" {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": "accountKey is required"})
		return
	}
	purpose := mediav1.MediaPurpose_MEDIA_PURPOSE_POST
	switch strings.ToUpper(strings.TrimSpace(r.FormValue("purpose"))) {
	case "AVATAR":
		purpose = mediav1.MediaPurpose_MEDIA_PURPOSE_AVATAR
	case "COMMUNITY_AVATAR":
		purpose = mediav1.MediaPurpose_MEDIA_PURPOSE_COMMUNITY_AVATAR
	}
	file, hdr, err := r.FormFile("file")
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": "file is required"})
		return
	}
	defer file.Close()
	raw, err := io.ReadAll(file)
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}

	pc, err := s.auth.ClientFor(r.Context(), prof, accountKey)
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	idem := deterministicIdempotencyKey(prof.Name, "quick_media", fmt.Sprintf("%s|%s|%d", accountKey, hdr.Filename, time.Now().UnixNano()))
	mediaID, err := UploadMediaBytes(r.Context(), pc, purpose, hdr.Filename, raw, idem)
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	uploadedAt := time.Now().UTC()
	isGif := strings.EqualFold(filepath.Ext(strings.TrimSpace(hdr.Filename)), ".gif")
	s.recordMediaUpload(mediaID, uploadedMediaMeta{UploadedAt: uploadedAt, IsGIF: isGif})
	writeJSON(w, http.StatusOK, map[string]any{
		"mediaId":    mediaID,
		"filename":   hdr.Filename,
		"isGif":      isGif,
		"uploadedAt": uploadedAt.Format(time.RFC3339),
	})
}

// composeErrorStatus maps an error from Quick Composer to an HTTP status code and reports:
//   - validationError: whether the client may safely rotate its idempotency clientId (only true for
//     deterministic input-validation rejections that could not have committed or started publishing);
//   - mayHaveCommitted: whether the upstream server may have already accepted or published the item
//     (lost reply, 5xx, timeout, or article publication already in progress/complete) so the UI warns
//     the operator before editing and resubmitting under a new ID.
func composeErrorStatus(err error) (status int, validationError, mayHaveCommitted bool) {
	var localErr localValidationError
	if errors.Is(err, errPreUploadedTooFar) || errors.As(err, &localErr) {
		return http.StatusBadRequest, true, false
	}
	if errors.Is(err, context.DeadlineExceeded) {
		return http.StatusGatewayTimeout, false, true
	}
	var cerr *connect.Error
	if errors.As(err, &cerr) {
		switch cerr.Code() {
		case connect.CodeInvalidArgument,
			connect.CodeOutOfRange:
			return http.StatusBadRequest, true, false
		case connect.CodeFailedPrecondition:
			// ArticleService returns FailedPrecondition when publication is already in progress or
			// complete (articles.locked()). Never treat FailedPrecondition as a validationError so
			// manual retries keep the same clientId and cannot create a second article.
			if isArticlePublishLockedError(err) {
				return http.StatusConflict, false, true
			}
			return http.StatusBadRequest, false, false
		case connect.CodePermissionDenied,
			connect.CodeNotFound,
			connect.CodeUnauthenticated:
			return http.StatusBadRequest, false, false
		case connect.CodeDeadlineExceeded:
			return http.StatusGatewayTimeout, false, true
		default:
			return http.StatusBadGateway, false, true
		}
	}
	return http.StatusBadGateway, false, true
}

func writeComposeError(w http.ResponseWriter, err error) {
	status, validationErr, mayHaveCommitted := composeErrorStatus(err)
	body := map[string]any{"error": err.Error()}
	if validationErr {
		body["validationError"] = true
	}
	if mayHaveCommitted {
		body["mayHaveCommitted"] = true
	}
	writeJSON(w, status, body)
}

func (s *Server) handleQuickPost(w http.ResponseWriter, r *http.Request) {
	prof, ok := s.requireWriteUnlocked(w)
	if !ok {
		return
	}
	var body struct {
		ClientID         string   `json:"clientId"`
		AccountKey       string   `json:"accountKey"`
		CommunityKey     string   `json:"communityKey"`
		PostType         string   `json:"postType"`
		Text             string   `json:"text"`
		MediaIDs         []string `json:"mediaIds"`
		HasGIF           bool     `json:"hasGif"`
		MediaUploadedAt  string   `json:"mediaUploadedAt"`
		AltTexts         []string `json:"altTexts"`
		PollChoices      []string `json:"pollChoices"`
		PollDurationMins int32    `json:"pollDurationMins"`
		ParentPostID     string   `json:"parentPostId"`
		ScheduledAt      string   `json:"scheduledAt"`
		Mode             string   `json:"mode"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error(), "validationError": true})
		return
	}
	clientID := strings.TrimSpace(body.ClientID)
	unlock := s.lockCompose(prof.Name, "post", clientID)
	defer unlock()

	rowID := fmt.Sprintf("quick_%d", time.Now().UnixNano())
	if clientID != "" {
		rowID = "quick_" + clientID
	}
	trackedGIF, uploadedAt := s.lookupMediaUploads(body.MediaIDs)
	if uploadedAt == nil && strings.TrimSpace(body.MediaUploadedAt) != "" {
		if ts, err := time.Parse(time.RFC3339, strings.TrimSpace(body.MediaUploadedAt)); err == nil {
			u := ts.UTC()
			uploadedAt = &u
		}
	}
	row := PostRow{
		RowID:            rowID,
		AccountKey:       body.AccountKey,
		CommunityKey:     body.CommunityKey,
		PostType:         body.PostType,
		Text:             body.Text,
		AltTexts:         body.AltTexts,
		PollChoices:      body.PollChoices,
		PollDurationMins: body.PollDurationMins,
		ParentRowID:      body.ParentPostID,
		ScheduledAt:      body.ScheduledAt,
		Mode:             body.Mode,
		MediaIDs:         body.MediaIDs,
		HasGIF:           body.HasGIF || trackedGIF,
		MediaUploadedAt:  uploadedAt,
	}
	if row.PostType == "" {
		row.PostType = "text"
	}

	// A scheduled post goes through syncPost (native SchedulePost or the drip queue) with or without media; the
	// already-uploaded media IDs travel on the row.
	if body.ScheduledAt != "" && body.Mode != "now" {
		status, msg, err := s.runner.syncPost(r.Context(), prof, &row, "")
		if err != nil {
			writeComposeError(w, err)
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"status": status, "message": msg, "postId": row.PostID, "scheduledId": row.ScheduledID})
		return
	}

	if existingID := s.vault.GetPostID(prof.Name, row.RowID); existingID != "" {
		writeJSON(w, http.StatusOK, map[string]any{
			"status":  "already published",
			"message": fmt.Sprintf("already published (post %s)", existingID),
			"postId":  existingID,
		})
		return
	}
	if existingSchedID := s.vault.GetScheduledPostID(prof.Name, row.RowID); existingSchedID != "" {
		writeJSON(w, http.StatusOK, map[string]any{
			"status":      "already scheduled",
			"message":     fmt.Sprintf("already scheduled (scheduled %s)", existingSchedID),
			"scheduledId": existingSchedID,
		})
		return
	}

	postID, err := s.runner.publishPostNow(r.Context(), prof, &row, "", nil)
	if err != nil {
		writeComposeError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"status": "published", "postId": postID})
}

func (s *Server) handleQuickArticle(w http.ResponseWriter, r *http.Request) {
	prof, ok := s.requireWriteUnlocked(w)
	if !ok {
		return
	}
	var body struct {
		ClientID        string `json:"clientId"`
		AccountKey      string `json:"accountKey"`
		Title           string `json:"title"`
		CoverMediaID    string `json:"coverMediaId"`
		CoverUploadedAt string `json:"coverUploadedAt"`
		BodyMarkdown    string `json:"bodyMarkdown"`
		Caption         string `json:"caption"`
		ScheduledAt     string `json:"scheduledAt"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error(), "validationError": true})
		return
	}
	clientID := strings.TrimSpace(body.ClientID)
	unlock := s.lockCompose(prof.Name, "article", clientID)
	defer unlock()

	rowID := fmt.Sprintf("quick_art_%d", time.Now().UnixNano())
	if clientID != "" {
		rowID = "quick_art_" + clientID
	}
	var coverUploadedAt *time.Time
	if body.CoverMediaID != "" {
		_, coverUploadedAt = s.lookupMediaUploads([]string{body.CoverMediaID})
		if coverUploadedAt == nil && strings.TrimSpace(body.CoverUploadedAt) != "" {
			if ts, err := time.Parse(time.RFC3339, strings.TrimSpace(body.CoverUploadedAt)); err == nil {
				u := ts.UTC()
				coverUploadedAt = &u
			}
		}
	}
	row := ArticleRow{
		RowID:           rowID,
		AccountKey:      body.AccountKey,
		Title:           body.Title,
		BodyMarkdown:    body.BodyMarkdown,
		Caption:         body.Caption,
		ScheduledAt:     body.ScheduledAt,
		CoverMediaID:    body.CoverMediaID,
		CoverUploadedAt: coverUploadedAt,
	}
	if body.ScheduledAt != "" {
		status, msg, err := s.runner.syncArticle(r.Context(), prof, &row, "")
		if err != nil {
			writeComposeError(w, err)
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"status": status, "message": msg, "articleId": row.ArticleID, "postId": row.PostID})
		return
	}

	if existingArtID := s.vault.GetArticleID(prof.Name, row.RowID); existingArtID != "" {
		writeJSON(w, http.StatusOK, map[string]any{
			"status":    "already published",
			"message":   fmt.Sprintf("already published (article %s)", existingArtID),
			"articleId": existingArtID,
			"postId":    s.vault.GetPostID(prof.Name, row.RowID),
		})
		return
	}

	artID, postID, err := s.runner.publishArticleNow(r.Context(), prof, &row, "", "")
	if err != nil {
		writeComposeError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"status": "published", "articleId": artID, "postId": postID})
}

func (s *Server) handleListQueue(w http.ResponseWriter, r *http.Request) {
	active, profiles, _ := s.vault.Profiles()
	filterEnv := active
	if r.URL.Query().Get("all") == "1" {
		filterEnv = ""
	}
	paused, items := s.queue.Snapshot(filterEnv)
	prodOK := s.prodUnlocked(profiles[EnvProd])
	now := time.Now().UTC()
	views := s.decorateQueueItems(items, active, prodOK, paused, now)
	writeJSON(w, http.StatusOK, map[string]any{
		"paused":    paused,
		"activeEnv": active,
		"items":     views,
	})
}

func (s *Server) handleToggleQueue(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Paused bool `json:"paused"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	if err := s.queue.SetPaused(body.Paused); err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]any{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"paused": body.Paused})
}

func (s *Server) handleRunQueueItem(w http.ResponseWriter, r *http.Request) {
	var body struct {
		ID string `json:"id"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	// The item runs against its own environment (ExecuteQueueItem), not the active one, so that is the lock to check:
	// a prod item stays locked even while dev is active.
	queued, found := s.queue.Item(body.ID)
	if !found {
		writeJSON(w, http.StatusNotFound, map[string]any{"error": fmt.Sprintf("queue item %q not found", body.ID)})
		return
	}
	_, profiles, _ := s.vault.Profiles()
	if !s.requireWriteUnlockedFor(w, profiles[queued.Env]) {
		return
	}
	item, err := s.queue.RunNow(r.Context(), body.ID)
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error(), "item": item})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"item": item})
}

func (s *Server) handleRetryQueueItem(w http.ResponseWriter, r *http.Request) {
	applyToQueueItem(w, r, s.queue.Retry)
}

func (s *Server) handleCancelQueueItem(w http.ResponseWriter, r *http.Request) {
	applyToQueueItem(w, r, s.queue.Cancel)
}

// applyToQueueItem decodes {"id": ...} and applies fn to that queue item.
func applyToQueueItem(w http.ResponseWriter, r *http.Request, fn func(id string) error) {
	var body struct {
		ID string `json:"id"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	if err := fn(body.ID); err != nil {
		writeJSON(w, http.StatusNotFound, map[string]any{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

// countErrors counts the issues of severity "error" (warnings do not block a sync).
func countErrors(issues []ValidationIssue) int {
	n := 0
	for _, i := range issues {
		if i.Severity == "error" {
			n++
		}
	}
	return n
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}
