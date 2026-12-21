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
)

// Vault manages local-only credentials, environment profiles, and synced ID mappings
// under .seedstudio/vault.json.
type Vault struct {
	mu   sync.RWMutex
	path string
	data VaultFile
}

// DefaultProfiles returns sensible starting profiles for emulator, dev, and prod.
func DefaultProfiles() map[EnvName]EnvProfile {
	return map[EnvName]EnvProfile{
		EnvEmulator: { //nolint:gosec // G101: the Auth emulator's placeholder key below is not a secret
			Name:            EnvEmulator,
			APIURL:          "http://127.0.0.1:8081",
			ProjectID:       "dzeroth-dev",
			WebAPIKey:       "fake-emulator-api-key",
			AuthEmulatorURL: "http://127.0.0.1:9099",
			ClientHeader:    "web/1",
			PaceMillis:      100,
		},
		EnvDev: {
			Name:         EnvDev,
			APIURL:       "https://dev.dzeroth.com/api",
			ProjectID:    "dzeroth-dev",
			WebAPIKey:    "",
			ClientHeader: "web/1",
			PaceMillis:   350,
		},
		EnvProd: {
			Name:         EnvProd,
			APIURL:       "https://dzeroth.com/api",
			ProjectID:    "dzeroth-prod",
			WebAPIKey:    "",
			ClientHeader: "web/1",
			PaceMillis:   500,
		},
	}
}

// OpenVault loads or initializes .seedstudio/vault.json.
func OpenVault(dir string) (*Vault, error) {
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return nil, fmt.Errorf("create seedstudio dir: %w", err)
	}
	v := &Vault{
		path: filepath.Join(dir, "vault.json"),
		data: VaultFile{
			ActiveEnv:   EnvEmulator,
			Profiles:    DefaultProfiles(),
			Accounts:    map[EnvName]map[string]VaultAccount{},
			Communities: map[EnvName]map[string]string{},
			Lists:       map[EnvName]map[string]string{},
			Posts:       map[EnvName]map[string]string{},
			Articles:    map[EnvName]map[string]string{},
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
	return v, nil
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
	if v.data.Lists == nil {
		v.data.Lists = map[EnvName]map[string]string{}
	}
	if v.data.Posts == nil {
		v.data.Posts = map[EnvName]map[string]string{}
	}
	if v.data.Articles == nil {
		v.data.Articles = map[EnvName]map[string]string{}
	}
}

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

func (v *Vault) ActiveProfile() EnvProfile {
	v.mu.RLock()
	defer v.mu.RUnlock()
	return v.data.Profiles[v.data.ActiveEnv]
}

func (v *Vault) Profiles() (EnvName, map[EnvName]EnvProfile, string) {
	v.mu.RLock()
	defer v.mu.RUnlock()
	cp := make(map[EnvName]EnvProfile, len(v.data.Profiles))
	for k, p := range v.data.Profiles {
		cp[k] = p
	}
	return v.data.ActiveEnv, cp, v.data.MediaRootDir
}

func (v *Vault) SetEnv(active EnvName, profile *EnvProfile, mediaRootDir string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if active != "" {
		if active != EnvEmulator && active != EnvDev && active != EnvProd {
			return fmt.Errorf("unknown env %q", active)
		}
		v.data.ActiveEnv = active
	}
	if profile != nil && profile.Name != "" {
		if profile.ClientHeader == "" {
			profile.ClientHeader = "web/1"
		}
		v.data.Profiles[profile.Name] = *profile
	}
	if mediaRootDir != "" {
		v.data.MediaRootDir = mediaRootDir
	}
	return v.saveLocked()
}

func (v *Vault) GetAccount(env EnvName, key string) (VaultAccount, bool) {
	v.mu.RLock()
	defer v.mu.RUnlock()
	acc, ok := v.data.Accounts[env][key]
	return acc, ok
}

func (v *Vault) ListAccounts(env EnvName) []VaultAccount {
	v.mu.RLock()
	defer v.mu.RUnlock()
	m := v.data.Accounts[env]
	out := make([]VaultAccount, 0, len(m))
	for _, a := range m {
		// Never leak passwords or tokens in list responses; callers needing them use GetAccount.
		a.Password = ""
		a.IDToken = ""
		a.RefreshToken = ""
		out = append(out, a)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].AccountKey < out[j].AccountKey })
	return out
}

func (v *Vault) UpsertAccount(env EnvName, acc VaultAccount) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if v.data.Accounts[env] == nil {
		v.data.Accounts[env] = map[string]VaultAccount{}
	}
	v.data.Accounts[env][acc.AccountKey] = acc
	return v.saveLocked()
}

// RemoveAccount drops one account from the environment's vault.
func (v *Vault) RemoveAccount(env EnvName, key string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	delete(v.data.Accounts[env], key)
	return v.saveLocked()
}

// ResetEnv forgets everything the vault recorded for one environment.
func (v *Vault) ResetEnv(env EnvName) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	delete(v.data.Accounts, env)
	delete(v.data.Communities, env)
	delete(v.data.Lists, env)
	delete(v.data.Posts, env)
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

func (v *Vault) SetArticleID(env EnvName, rowID, articleID string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	if v.data.Articles[env] == nil {
		v.data.Articles[env] = map[string]string{}
	}
	v.data.Articles[env][rowID] = articleID
	return v.saveLocked()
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
		"accounts":    provisioned,
		"paused":      paused,
		"communities": len(v.data.Communities[env]),
		"lists":       len(v.data.Lists[env]),
		"posts":       len(v.data.Posts[env]),
		"articles":    len(v.data.Articles[env]),
	}
}

// DevAllowlistSnippet generates copy-pasteable Terraform tfvars lines for infra/terraform/envs/dev/terraform.tfvars
// containing all provisioned starter account UIDs in dev (and notes that prod gives them full access like real users).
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
	allCSV := strings.Join(uids, ",")
	creators := uids
	if len(creators) > 10 {
		creators = creators[:10]
	}
	creatorsCSV := strings.Join(creators, ",")

	var b strings.Builder
	fmt.Fprintf(&b, "# Generated by Dzeroth Seed Studio for environment: %s (%d accounts)\n", env, len(uids))
	b.WriteString("# Paste into infra/terraform/envs/dev/terraform.tfvars (git-ignored).\n")
	b.WriteString("# In prod, all 20 accounts are normal verified users with full access.\n\n")
	fmt.Fprintf(&b, "# Curated 'Who to follow' starter accounts (supports up to 20 UIDs)\n")
	fmt.Fprintf(&b, "suggested_user_ids = %q\n\n", allCSV)
	b.WriteString("# Seed accounts: their activity earns no ranking points, adds nothing to trends and shows in no\n")
	b.WriteString("# creator's insights; they are on no leaderboard (set this in dev and prod)\n")
	fmt.Fprintf(&b, "seed_account_uids = %q\n\n", allCSV)
	fmt.Fprintf(&b, "# Community creators allowlist (max 10 UIDs; or set community_creation = \"open\")\n")
	fmt.Fprintf(&b, "community_creators = %q\n\n", creatorsCSV)
	b.WriteString("# Dev feature allowlists (ensure scripts/promotion/flag-ceiling.json allows 20 UIDs in dev if using allowlist mode,\n")
	b.WriteString("# or set these flags to \"on\" in dev so all 20 starter accounts have full access like prod):\n")
	flags := []string{
		"feature_posts_allowlist",
		"feature_media_allowlist",
		"feature_engagement_allowlist",
		"feature_bookmarks_allowlist",
		"feature_communities_allowlist",
		"feature_lists_allowlist",
		"feature_articles_allowlist",
		"feature_polls_allowlist",
		"feature_gif_allowlist",
		"feature_scheduled_posts_allowlist",
		"feature_profile_extras_allowlist",
		"feature_profile_tabs_allowlist",
		"feature_search_allowlist",
		"feature_trends_allowlist",
	}
	for _, f := range flags {
		fmt.Fprintf(&b, "%s = %q\n", f, allCSV)
	}
	return b.String()
}

func generateRandomPassword() (string, error) {
	buf := make([]byte, 24)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return "Dz!" + base64.RawURLEncoding.EncodeToString(buf), nil
}
