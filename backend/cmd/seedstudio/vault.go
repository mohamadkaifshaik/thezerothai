package main

import (
	"crypto/rand"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"
)

// Vault manages local-only environment profiles and synced ID mappings under .seedstudio/vault.json,
// while storing sensitive secrets (account passwords and App Check debug tokens) strictly in SecretStore.
type Vault struct {
	mu      sync.RWMutex
	path    string
	secrets SecretStore
	data    VaultFile
}

// legacyVaultFile is used ONLY during startup migration to detect plaintext secrets left by older versions
// of Seed Studio before moving them into the OS keychain and rewriting vault.json without them.
type legacyVaultFile struct {
	Profiles map[EnvName]struct {
		AppCheckDebugToken string `json:"appCheckDebugToken,omitempty"`
	} `json:"profiles"`
	Accounts map[EnvName]map[string]struct {
		Password string `json:"password,omitempty"`
		IDToken  string `json:"idToken,omitempty"`
	} `json:"accounts"`
}

// currentClientHeader is the x-dz-client value of today's web app (kClientLevel in app/lib/core/app_build.dart).
const currentClientHeader = "web/2"

// DefaultProfiles returns sensible starting profiles for emulator, dev, and prod.
func DefaultProfiles() map[EnvName]EnvProfile {
	return map[EnvName]EnvProfile{
		EnvEmulator: { //nolint:gosec // G101: the Auth emulator's placeholder key below is not a secret
			Name:            EnvEmulator,
			APIURL:          "http://127.0.0.1:8081",
			ProjectID:       "demo-dzeroth-local", // the project of every local emulator run (Makefile, EMULATOR_PROJECT)
			WebAPIKey:       "fake-emulator-api-key",
			AuthEmulatorURL: "http://127.0.0.1:9099",
			ClientHeader:    currentClientHeader,
			PaceMillis:      100,
		},
		EnvDev: {
			Name:         EnvDev,
			APIURL:       "https://dev.dzeroth.com/api",
			ProjectID:    "dzeroth-dev",
			WebAPIKey:    "",
			ClientHeader: currentClientHeader,
			PaceMillis:   350,
		},
		EnvProd: {
			Name:         EnvProd,
			APIURL:       "https://dzeroth.com/api",
			ProjectID:    "dzeroth-prod",
			WebAPIKey:    "",
			ClientHeader: currentClientHeader,
			PaceMillis:   500,
		},
	}
}

// OpenVault loads or initializes .seedstudio/vault.json backed by the default SecretStore.
func OpenVault(dir string) (*Vault, error) {
	return OpenVaultWithSecrets(dir, newDefaultSecretStore())
}

// OpenVaultWithSecrets loads or initializes .seedstudio/vault.json using secrets for account passwords
// and App Check debug tokens. Any legacy plaintext secrets found in vault.json are migrated into secrets
// first and wiped from vault.json only after every keychain write succeeds.
func OpenVaultWithSecrets(dir string, secrets SecretStore) (*Vault, error) {
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return nil, fmt.Errorf("create seedstudio dir: %w", err)
	}
	if secrets == nil {
		secrets = newDefaultSecretStore()
	}
	v := &Vault{
		path:    filepath.Join(dir, "vault.json"),
		secrets: secrets,
		data: VaultFile{
			ActiveEnv:           EnvEmulator,
			Profiles:            DefaultProfiles(),
			Accounts:            map[EnvName]map[string]VaultAccount{},
			Communities:         map[EnvName]map[string]string{},
			CommunitySyncHashes: map[EnvName]map[string]string{},
			Lists:               map[EnvName]map[string]string{},
			ListSyncHashes:      map[EnvName]map[string]string{},
			Posts:               map[EnvName]map[string]string{},
			ScheduledPosts:      map[EnvName]map[string]string{},
			Articles:            map[EnvName]map[string]string{},
		},
	}
	raw, err := os.ReadFile(v.path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			if saveErr := v.saveLocked(); saveErr != nil {
				return nil, saveErr
			}
			return v, nil
		}
		return nil, fmt.Errorf("read vault: %w", err)
	}
	if err := json.Unmarshal(raw, &v.data); err != nil {
		return nil, fmt.Errorf("parse vault: %w", err)
	}
	v.ensureMapsLocked()
	// Any account already provisioned in Firebase (non-empty UID) must never have its password
	// silently regenerated if its OS keychain entry is missing — even in vaults migrated before
	// PasswordStored existed.
	for env, accs := range v.data.Accounts {
		for key, acc := range accs {
			if acc.UID != "" && !acc.PasswordStored {
				acc.PasswordStored = true
				accs[key] = acc
			}
		}
		v.data.Accounts[env] = accs
	}

	var legacy legacyVaultFile
	if err := json.Unmarshal(raw, &legacy); err != nil {
		return nil, fmt.Errorf("parse legacy vault secrets: %w", err)
	}
	if err := v.migrateLegacySecretsLocked(legacy); err != nil {
		return nil, err
	}
	return v, nil
}

// migrateLegacySecretsLocked moves any plaintext secrets present in an older vault.json into SecretStore,
// then rewrites vault.json so plaintext is wiped only once every keychain write has succeeded.
func (v *Vault) migrateLegacySecretsLocked(legacy legacyVaultFile) error {
	needsRewrite := false
	for env, p := range legacy.Profiles {
		tok := strings.TrimSpace(p.AppCheckDebugToken)
		if tok == "" {
			continue
		}
		if err := v.secrets.Set(keyringService, appCheckTokenKey(env), tok); err != nil {
			return fmt.Errorf("migrate App Check debug token for %s to keychain: %w", env, err)
		}
		if prof, ok := v.data.Profiles[env]; ok {
			prof.AppCheckDebugToken = tok
			v.data.Profiles[env] = prof
		}
		needsRewrite = true
	}
	for env, accs := range legacy.Accounts {
		for key, a := range accs {
			if a.IDToken != "" {
				needsRewrite = true
			}
			if a.Password == "" {
				continue
			}
			if err := v.secrets.Set(keyringService, accountPasswordKey(env, key), a.Password); err != nil {
				return fmt.Errorf("migrate password for %s/%s to keychain: %w", env, key, err)
			}
			if cur, ok := v.data.Accounts[env][key]; ok {
				cur.Password = a.Password
				cur.PasswordStored = true
				v.data.Accounts[env][key] = cur
			}
			needsRewrite = true
		}
	}
	if needsRewrite {
		if err := v.saveLocked(); err != nil {
			return fmt.Errorf("wipe migrated plaintext secrets from vault.json: %w", err)
		}
	}
	return nil
}

func (v *Vault) ensureMapsLocked() {
	if v.data.Profiles == nil {
		v.data.Profiles = DefaultProfiles()
	} else {
		for k, def := range DefaultProfiles() {
			if _, ok := v.data.Profiles[k]; !ok {
				v.data.Profiles[k] = def
			}
		}
	}
	if v.data.ActiveEnv == "" {
		v.data.ActiveEnv = EnvEmulator
	}
	if v.data.Accounts == nil {
		v.data.Accounts = map[EnvName]map[string]VaultAccount{}
	}
	if v.data.Communities == nil {
		v.data.Communities = map[EnvName]map[string]string{}
	}
	if v.data.CommunitySyncHashes == nil {
		v.data.CommunitySyncHashes = map[EnvName]map[string]string{}
	}
	if v.data.Lists == nil {
		v.data.Lists = map[EnvName]map[string]string{}
	}
	if v.data.ListSyncHashes == nil {
		v.data.ListSyncHashes = map[EnvName]map[string]string{}
	}
	if v.data.Posts == nil {
		v.data.Posts = map[EnvName]map[string]string{}
	}
	if v.data.ScheduledPosts == nil {
		v.data.ScheduledPosts = map[EnvName]map[string]string{}
	}
	if v.data.Articles == nil {
		v.data.Articles = map[EnvName]map[string]string{}
	}
}

// saveLocked persists non-secret vault metadata to vault.json. Sensitive fields (VaultAccount.Password,
// VaultAccount.IDToken, VaultAccount.TokenExpiry, EnvProfile.AppCheckDebugToken) carry `json:"-"` tags
// so saveLocked structurally cannot serialize them to disk.
func (v *Vault) saveLocked() error {
	raw, err := json.MarshalIndent(v.data, "", "  ")
	if err != nil {
		return err
	}
	tmp := v.path + ".tmp"
	if err := os.WriteFile(tmp, raw, 0o600); err != nil {
		return err
	}
	return os.Rename(tmp, v.path)
}

func (v *Vault) ActiveEnv() EnvName {
	v.mu.RLock()
	defer v.mu.RUnlock()
	return v.data.ActiveEnv
}

func (v *Vault) loadAppCheckTokenLocked(env EnvName) string {
	if tok, err := v.secrets.Get(keyringService, appCheckTokenKey(env)); err == nil {
		return tok
	}
	return ""
}

func (v *Vault) GetAppCheckDebugToken(env EnvName) (string, error) {
	v.mu.RLock()
	defer v.mu.RUnlock()
	tok, err := v.secrets.Get(keyringService, appCheckTokenKey(env))
	if errors.Is(err, ErrSecretNotFound) {
		return "", nil
	}
	return tok, err
}

func (v *Vault) HasAppCheckDebugToken(env EnvName) bool {
	tok, err := v.GetAppCheckDebugToken(env)
	return err == nil && strings.TrimSpace(tok) != ""
}

func (v *Vault) ActiveProfile() EnvProfile {
	v.mu.RLock()
	defer v.mu.RUnlock()
	p := v.data.Profiles[v.data.ActiveEnv]
	if p.AppCheckDebugToken == "" {
		p.AppCheckDebugToken = v.loadAppCheckTokenLocked(p.Name)
	}
	return p
}

func (v *Vault) Profiles() (EnvName, map[EnvName]EnvProfile, string) {
	v.mu.RLock()
	defer v.mu.RUnlock()
	cp := make(map[EnvName]EnvProfile, len(v.data.Profiles))
	for k, p := range v.data.Profiles {
		if p.AppCheckDebugToken == "" {
			p.AppCheckDebugToken = v.loadAppCheckTokenLocked(k)
		}
		cp[k] = p
	}
	return v.data.ActiveEnv, cp, v.data.MediaRootDir
}

func (v *Vault) SetEnv(active EnvName, profile *EnvProfile, mediaRootDir string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if active != "" {
		if !knownEnv(active) {
			return fmt.Errorf("unknown env %q", active)
		}
		v.data.ActiveEnv = active
	}
	if profile != nil && profile.Name != "" {
		if !knownEnv(profile.Name) {
			return fmt.Errorf("unknown env %q", profile.Name)
		}
		prev := v.data.Profiles[profile.Name]
		next := *profile
		if next.ClientHeader == "" {
			next.ClientHeader = currentClientHeader
		}
		// Preserve stored WebAPIKey and keychain AppCheckDebugToken when left blank in Settings.
		if strings.TrimSpace(next.WebAPIKey) == "" {
			next.WebAPIKey = prev.WebAPIKey
		}
		if tok := strings.TrimSpace(next.AppCheckDebugToken); tok != "" {
			if err := v.secrets.Set(keyringService, appCheckTokenKey(next.Name), tok); err != nil {
				return fmt.Errorf("save App Check debug token for %s in keychain: %w", next.Name, err)
			}
			next.AppCheckDebugToken = tok
		} else {
			next.AppCheckDebugToken = v.loadAppCheckTokenLocked(next.Name)
		}
		v.data.Profiles[next.Name] = next
	}
	if mediaRootDir != "" {
		v.data.MediaRootDir = mediaRootDir
	}
	return v.saveLocked()
}

// ClearAppCheckDebugToken removes the stored App Check debug token for env from the OS keychain and memory.
func (v *Vault) ClearAppCheckDebugToken(env EnvName) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if !knownEnv(env) {
		return fmt.Errorf("unknown env %q", env)
	}
	if err := v.secrets.Delete(keyringService, appCheckTokenKey(env)); err != nil && !errors.Is(err, ErrSecretNotFound) {
		return fmt.Errorf("delete App Check debug token for %s from keychain: %w", env, err)
	}
	if p, ok := v.data.Profiles[env]; ok {
		p.AppCheckDebugToken = ""
		v.data.Profiles[env] = p
	}
	return v.saveLocked()
}

// knownEnv reports one of the three environments Seed Studio knows (emulator, dev, prod).
func knownEnv(e EnvName) bool { return e == EnvEmulator || e == EnvDev || e == EnvProd }

// GetAccountWithSecret loads account metadata plus its password from the OS keychain, returning any
// backend keychain error instead of silently returning an empty password.
func (v *Vault) GetAccountWithSecret(env EnvName, key string) (VaultAccount, bool, error) {
	v.mu.RLock()
	defer v.mu.RUnlock()
	acc, ok := v.data.Accounts[env][key]
	if !ok {
		return VaultAccount{}, false, nil
	}
	if acc.Password == "" {
		pw, err := v.secrets.Get(keyringService, accountPasswordKey(env, key))
		switch {
		case err == nil:
			acc.Password = pw
		case errors.Is(err, ErrSecretNotFound):
			// No keychain entry; caller checks acc.PasswordStored to distinguish a brand-new account from a missing secret.
		default:
			return acc, true, fmt.Errorf("read password for %s/%s from OS keychain: %w", env, key, err)
		}
	}
	return acc, true, nil
}

func (v *Vault) GetAccount(env EnvName, key string) (VaultAccount, bool) {
	acc, ok, _ := v.GetAccountWithSecret(env, key)
	return acc, ok
}

func (v *Vault) ListAccounts(env EnvName) []VaultAccount {
	v.mu.RLock()
	defer v.mu.RUnlock()
	m := v.data.Accounts[env]
	out := make([]VaultAccount, 0, len(m))
	for _, a := range m {
		// Never leak passwords or tokens in list responses; callers needing them use GetAccountWithSecret.
		a.Password = ""
		a.IDToken = ""
		out = append(out, a)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].AccountKey < out[j].AccountKey })
	return out
}

func (v *Vault) UpsertAccount(env EnvName, acc VaultAccount) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if existing, ok := v.data.Accounts[env][acc.AccountKey]; ok && (existing.PasswordStored || existing.UID != "") {
		acc.PasswordStored = true
	}
	if acc.UID != "" {
		acc.PasswordStored = true
	}
	if acc.Password != "" {
		if err := v.secrets.Set(keyringService, accountPasswordKey(env, acc.AccountKey), acc.Password); err != nil {
			return fmt.Errorf("save password for %s/%s in keychain: %w", env, acc.AccountKey, err)
		}
		acc.PasswordStored = true
	} else if !acc.PasswordStored {
		if err := v.secrets.Delete(keyringService, accountPasswordKey(env, acc.AccountKey)); err != nil && !errors.Is(err, ErrSecretNotFound) {
			return fmt.Errorf("delete password for %s/%s from keychain: %w", env, acc.AccountKey, err)
		}
	}
	if v.data.Accounts[env] == nil {
		v.data.Accounts[env] = map[string]VaultAccount{}
	}
	v.data.Accounts[env][acc.AccountKey] = acc
	return v.saveLocked()
}

// RemoveAccount drops one account from the environment's vault and removes its password from the keychain.
func (v *Vault) RemoveAccount(env EnvName, key string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if err := v.secrets.Delete(keyringService, accountPasswordKey(env, key)); err != nil && !errors.Is(err, ErrSecretNotFound) {
		return fmt.Errorf("delete password for %s/%s from keychain: %w", env, key, err)
	}
	delete(v.data.Accounts[env], key)
	return v.saveLocked()
}

// ResetEnv forgets everything the vault recorded for one environment and removes its account passwords from the keychain.
func (v *Vault) ResetEnv(env EnvName) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	for key := range v.data.Accounts[env] {
		if err := v.secrets.Delete(keyringService, accountPasswordKey(env, key)); err != nil && !errors.Is(err, ErrSecretNotFound) {
			return fmt.Errorf("delete password for %s/%s from keychain: %w", env, key, err)
		}
	}
	delete(v.data.Accounts, env)
	delete(v.data.Communities, env)
	delete(v.data.CommunitySyncHashes, env)
	delete(v.data.Lists, env)
	delete(v.data.ListSyncHashes, env)
	delete(v.data.Posts, env)
	delete(v.data.ScheduledPosts, env)
	delete(v.data.Articles, env)
	return v.saveLocked()
}

func (v *Vault) SetAccountPaused(env EnvName, key string, paused bool) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	acc, ok := v.data.Accounts[env][key]
	if !ok {
		return fmt.Errorf("account %q not found in %s", key, env)
	}
	acc.Paused = paused
	v.data.Accounts[env][key] = acc
	return v.saveLocked()
}

// DropAccountToken forgets the account's cached ID token if it is still token (a newer one is kept), so the next
// call signs in again.
func (v *Vault) DropAccountToken(env EnvName, key, token string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	acc, ok := v.data.Accounts[env][key]
	if !ok || acc.IDToken != token {
		return nil
	}
	acc.IDToken = ""
	acc.TokenExpiry = time.Time{}
	v.data.Accounts[env][key] = acc
	return v.saveLocked()
}

func (v *Vault) SetCommunityID(env EnvName, key, id string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if v.data.Communities[env] == nil {
		v.data.Communities[env] = map[string]string{}
	}
	v.data.Communities[env][key] = id
	return v.saveLocked()
}

func (v *Vault) GetCommunityID(env EnvName, key string) string {
	v.mu.RLock()
	defer v.mu.RUnlock()
	return v.data.Communities[env][key]
}

func (v *Vault) setSyncHash(target *map[EnvName]map[string]string, env EnvName, key, hash string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if hash == "" {
		if _, exists := (*target)[env][key]; !exists {
			return nil
		}
		delete((*target)[env], key)
		return v.saveLocked()
	}
	if *target == nil {
		*target = map[EnvName]map[string]string{}
	}
	if (*target)[env] == nil {
		(*target)[env] = map[string]string{}
	}
	(*target)[env][key] = hash
	return v.saveLocked()
}

func (v *Vault) SetCommunitySyncHash(env EnvName, key, hash string) error {
	return v.setSyncHash(&v.data.CommunitySyncHashes, env, key, hash)
}

func (v *Vault) GetCommunitySyncHash(env EnvName, key string) string {
	v.mu.RLock()
	defer v.mu.RUnlock()
	return v.data.CommunitySyncHashes[env][key]
}

func (v *Vault) CommunitiesMap(env EnvName) map[string]string {
	v.mu.RLock()
	defer v.mu.RUnlock()
	out := make(map[string]string, len(v.data.Communities[env]))
	for k, val := range v.data.Communities[env] {
		out[k] = val
	}
	return out
}

func (v *Vault) SetListID(env EnvName, key, id string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if v.data.Lists[env] == nil {
		v.data.Lists[env] = map[string]string{}
	}
	v.data.Lists[env][key] = id
	return v.saveLocked()
}

func (v *Vault) GetListID(env EnvName, key string) string {
	v.mu.RLock()
	defer v.mu.RUnlock()
	return v.data.Lists[env][key]
}

func (v *Vault) SetListSyncHash(env EnvName, key, hash string) error {
	return v.setSyncHash(&v.data.ListSyncHashes, env, key, hash)
}

func (v *Vault) GetListSyncHash(env EnvName, key string) string {
	v.mu.RLock()
	defer v.mu.RUnlock()
	return v.data.ListSyncHashes[env][key]
}

func (v *Vault) SetPostID(env EnvName, rowID, postID string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if v.data.Posts[env] == nil {
		v.data.Posts[env] = map[string]string{}
	}
	v.data.Posts[env][rowID] = postID
	return v.saveLocked()
}

func (v *Vault) GetPostID(env EnvName, rowID string) string {
	v.mu.RLock()
	defer v.mu.RUnlock()
	return v.data.Posts[env][rowID]
}

func (v *Vault) SetScheduledPostID(env EnvName, rowID, scheduledID string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if v.data.ScheduledPosts[env] == nil {
		v.data.ScheduledPosts[env] = map[string]string{}
	}
	v.data.ScheduledPosts[env][rowID] = scheduledID
	return v.saveLocked()
}

func (v *Vault) GetScheduledPostID(env EnvName, rowID string) string {
	v.mu.RLock()
	defer v.mu.RUnlock()
	return v.data.ScheduledPosts[env][rowID]
}

func (v *Vault) SetArticleID(env EnvName, rowID, articleID string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if v.data.Articles[env] == nil {
		v.data.Articles[env] = map[string]string{}
	}
	v.data.Articles[env][rowID] = articleID
	return v.saveLocked()
}

func (v *Vault) GetArticleID(env EnvName, rowID string) string {
	v.mu.RLock()
	defer v.mu.RUnlock()
	return v.data.Articles[env][rowID]
}

func (v *Vault) Stats(env EnvName) map[string]int {
	v.mu.RLock()
	defer v.mu.RUnlock()
	provisioned := 0
	paused := 0
	for _, a := range v.data.Accounts[env] {
		if a.UID != "" {
			provisioned++
		}
		if a.Paused {
			paused++
		}
	}
	return map[string]int{
		"accounts":       provisioned,
		"paused":         paused,
		"communities":    len(v.data.Communities[env]),
		"lists":          len(v.data.Lists[env]),
		"posts":          len(v.data.Posts[env]),
		"scheduledPosts": len(v.data.ScheduledPosts[env]),
		"articles":       len(v.data.Articles[env]),
	}
}

// Limits of the Terraform variables DevAllowlistSnippet fills (infra/terraform/envs/*/variables.tf and the config
// loaders): a list longer than its limit fails terraform plan, so the snippet never prints one.
const (
	maxSuggestedUserIDs = 20 // suggested_user_ids (config.MaxSuggestedUserIDs)
	maxCommunityCreator = 10 // community_creators
)

// snippetFlags are the dev feature flags the starter accounts need. Each is a Terraform variable of envs/dev whose
// ceiling in scripts/promotion/flag-ceiling.json allows "on"; their dev allowlists are capped at 3-6 uids there, too few
// for the starter accounts, so the snippet turns them on instead.
var snippetFlags = []string{
	"feature_posts", "feature_media", "feature_engagement", "feature_bookmarks", "feature_communities",
	"feature_lists", "feature_polls", "feature_gif", "feature_scheduled_posts", "feature_profile_extras",
	"feature_profile_tabs", "feature_search", "feature_trends",
}

// snippetFlagNotes are the prerequisites envs/dev/terraform.tfvars.example gives for turning a snippet flag on, printed
// above the flag so following the snippet never turns one on too early.
var snippetFlagNotes = map[string]string{
	"feature_profile_tabs": "# profile_tabs: only once both posts indexes are READY and `opsctl backfill-has-media` has run in dev; leave it off until then.\n",
	"feature_polls":        "# polls: never ahead of engagement (turn engagement on first).\n",
	"feature_gif":          "# gif: never ahead of media (turn media on first).\n",
}

// DevAllowlistSnippet generates copy-pasteable Terraform tfvars lines for envs/<env>/terraform.tfvars with the
// provisioned starter account UIDs. Every list is cut to its variable's limit, with a note saying what was left out.
func (v *Vault) DevAllowlistSnippet(env EnvName) string {
	accounts := v.ListAccounts(env)
	var uids []string
	for _, a := range accounts {
		if a.UID != "" {
			uids = append(uids, a.UID)
		}
	}
	if len(uids) == 0 {
		return "# No provisioned accounts yet in " + string(env) + ".\n# Sync the Accounts tab first to populate Firebase UIDs."
	}

	var b strings.Builder
	list := func(comment, name string, max int) {
		b.WriteString(comment)
		picked := uids
		if len(picked) > max {
			picked = picked[:max]
			fmt.Fprintf(&b, "# Only the first %d of %d accounts fit (at most %d uids); the rest are left out.\n", max, len(uids), max)
		}
		fmt.Fprintf(&b, "%s = %q\n\n", name, strings.Join(picked, ","))
	}

	fmt.Fprintf(&b, "# Generated by Dzeroth Seed Studio for environment: %s (%d accounts)\n", env, len(uids))
	fmt.Fprintf(&b, "# Paste into infra/terraform/envs/%s/terraform.tfvars (git-ignored), then plan and apply.\n\n", tfEnvDir(env))
	list("# Curated 'Who to follow' starter accounts\n", "suggested_user_ids", maxSuggestedUserIDs)
	list("# Community creators allowlist (or set community_creation = \"open\")\n", "community_creators", maxCommunityCreator)
	if env != EnvProd {
		b.WriteString("# Dev feature flags: the dev allowlists are capped at 3-6 uids (scripts/promotion/flag-ceiling.json),\n")
		b.WriteString("# so turn these on in dev for the starter accounts to have full access like prod. Skip any already on.\n")
		for _, f := range snippetFlags {
			if note, ok := snippetFlagNotes[f]; ok {
				b.WriteString(note)
			}
			fmt.Fprintf(&b, "%s = \"on\"\n", f)
		}
	}
	return b.String()
}

// tfEnvDir is the infra/terraform/envs directory of env (the emulator has none: dev's is the closest).
func tfEnvDir(env EnvName) string {
	if env == EnvProd {
		return "prod"
	}
	return "dev"
}

func generateRandomPassword() (string, error) {
	buf := make([]byte, 24)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return "Dz!" + base64.RawURLEncoding.EncodeToString(buf), nil
}
