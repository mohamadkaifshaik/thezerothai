package config

import (
	"fmt"
	"os"
	"strings"
	"unicode"
)

type environment struct {
	name, projectID, cursorKey string
	degraded                   DegradedMode
	appCheck                   AppCheckMode
}

// localCursorKey is the CURSOR_HMAC_KEY of ENV=local when none is set. It is in the repository, so it is no secret.
const localCursorKey = "local-dev-only-cursor-hmac-key-not-for-prod"

// minCursorKeyBytes is the shortest CURSOR_HMAC_KEY a deployed env accepts. Terraform generates 64 (modules/secrets).
const minCursorKeyBytes = 32

func loadEnvironment() (environment, error) {
	env := getenv("ENV", "local")

	// Exact match only: every relaxed branch below keys on env == "local" or env == "prod", so a typo such as
	// "Prod" or "staging" must not slip through as a third, half-permissive environment.
	if env != "local" && env != "dev" && env != "prod" {
		return environment{}, fmt.Errorf("config: invalid ENV %q (want local|dev|prod)", env)
	}

	// Cloud Run sets K_SERVICE (services) or CLOUD_RUN_JOB (jobs). ENV=local relaxes auth (unauthenticated
	// /internal/*, AllowAll moderator, hard-coded cursor key, App Check monitor), so a missing ENV there must
	// fail closed, not default to it.
	if env == "local" && (os.Getenv("K_SERVICE") != "" || os.Getenv("CLOUD_RUN_JOB") != "") {
		return environment{}, fmt.Errorf("config: ENV=local (or unset) is refused on Cloud Run (K_SERVICE or CLOUD_RUN_JOB is set); set ENV to dev or prod")
	}

	// Emulator hosts redirect the client libraries (and, for Auth, accept unsigned tokens), so they are local-only.
	if env != "local" {
		for _, k := range []string{"FIREBASE_AUTH_EMULATOR_HOST", "FIRESTORE_EMULATOR_HOST", "PUBSUB_EMULATOR_HOST", "STORAGE_EMULATOR_HOST"} {
			if os.Getenv(k) != "" {
				return environment{}, fmt.Errorf("config: %s must not be set in env %q", k, env)
			}
		}
	}

	// FIREBASE_PROJECT_ID is the canonical var (Terraform sets it); GOOGLE_CLOUD_PROJECT, GCP_PROJECT_ID
	// and GCP_PROJECT are accepted fallbacks so this also runs unmodified under tooling/environments that
	// only set one of Google's own conventional project-id vars (B2).
	projectID := firstNonEmpty(
		os.Getenv("FIREBASE_PROJECT_ID"),
		os.Getenv("GOOGLE_CLOUD_PROJECT"),
		os.Getenv("GCP_PROJECT_ID"),
		os.Getenv("GCP_PROJECT"),
	)
	if projectID == "" {
		if env == "local" {
			projectID = "demo-dzeroth-local"
		} else {
			return environment{}, fmt.Errorf(
				"config: one of FIREBASE_PROJECT_ID, GOOGLE_CLOUD_PROJECT, GCP_PROJECT_ID or GCP_PROJECT is required in env %q", env)
		}
	}

	degraded := DegradedMode(getenv("DEGRADED_MODE", string(DegradedOff)))
	if !degraded.valid() {
		return environment{}, fmt.Errorf("config: invalid DEGRADED_MODE %q (want off|readonly|nomedia)", degraded)
	}

	appCheckDefault := string(AppCheckEnforce)
	if env == "local" {
		appCheckDefault = string(AppCheckMonitor)
	}
	appCheck := AppCheckMode(getenv("APP_CHECK_MODE", appCheckDefault))
	if !appCheck.valid() {
		return environment{}, fmt.Errorf("config: invalid APP_CHECK_MODE %q (want enforce|monitor)", appCheck)
	}

	cursorKey := os.Getenv("CURSOR_HMAC_KEY")
	if cursorKey == "" {
		if env == "local" {
			cursorKey = localCursorKey
		} else {
			return environment{}, fmt.Errorf(
				"config: CURSOR_HMAC_KEY is required in env %q (Secret Manager secret %q wired to this env var)", env, "cursor-hmac-key")
		}
	}
	// The key signs page tokens and is the root of the log pseudonyms, so a deployed env refuses one that is short, public, or
	// carries the newline of a secret pasted by hand. The message never holds the value.
	if env != "local" && (len(cursorKey) < minCursorKeyBytes || cursorKey == localCursorKey || strings.ContainsFunc(cursorKey, unicode.IsSpace)) {
		return environment{}, fmt.Errorf(
			"config: CURSOR_HMAC_KEY in env %q must be at least %d bytes with no whitespace, and not the local placeholder", env, minCursorKeyBytes)
	}

	return environment{name: env, projectID: projectID, cursorKey: cursorKey, degraded: degraded, appCheck: appCheck}, nil
}

type deploymentIdentity struct {
	emulator      bool
	audience      string
	allowedEmails []string
}

func loadDeploymentIdentity(env string) (deploymentIdentity, error) {
	// With the Auth emulator variable set, the Admin SDK accepts unsigned tokens. That must
	// never be true in a deployed environment, so refuse to start.
	authEmulator := os.Getenv("FIREBASE_AUTH_EMULATOR_HOST") != ""
	if authEmulator && env != "local" {
		return deploymentIdentity{}, fmt.Errorf("config: FIREBASE_AUTH_EMULATOR_HOST must not be set in env %q (the Admin SDK would accept unsigned tokens)", env)
	}

	allowedEmails := splitCSV(os.Getenv("INTERNAL_OIDC_ALLOWED_EMAILS"))
	internalOIDCAudience := os.Getenv("INTERNAL_OIDC_AUDIENCE")

	// M8: fail closed outside local. Without both of these, pkg/platform/pubsubpush would leave
	// /internal/* (Pub/Sub push, Cloud Scheduler) unauthenticated — acceptable only in local dev, where no
	// real push subscription exists to forge a call from.
	if env != "local" {
		switch {
		case internalOIDCAudience == "" && len(allowedEmails) == 0:
			return deploymentIdentity{}, fmt.Errorf("config: INTERNAL_OIDC_AUDIENCE and INTERNAL_OIDC_ALLOWED_EMAILS are both required in env %q", env)
		case internalOIDCAudience == "":
			return deploymentIdentity{}, fmt.Errorf("config: INTERNAL_OIDC_AUDIENCE is required in env %q", env)
		case len(allowedEmails) == 0:
			return deploymentIdentity{}, fmt.Errorf("config: INTERNAL_OIDC_ALLOWED_EMAILS is required in env %q", env)
		}
		if err := checkHTTPSURL(env, "INTERNAL_OIDC_AUDIENCE", internalOIDCAudience); err != nil {
			return deploymentIdentity{}, err
		}
		if err := checkEmails("INTERNAL_OIDC_ALLOWED_EMAILS", allowedEmails); err != nil {
			return deploymentIdentity{}, err
		}
	}

	return deploymentIdentity{emulator: authEmulator, audience: internalOIDCAudience, allowedEmails: allowedEmails}, nil
}
