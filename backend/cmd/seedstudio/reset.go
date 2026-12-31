package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"time"

	"connectrpc.com/connect"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
)

// Reset removes everything Seed Studio created in the emulator or dev: every vault account is deleted through the
// API's own DeleteAccount (whose erasers remove the account's posts, articles, lists, communities, follows and
// engagement), pending drip-queue items are cancelled, and the environment's vault mappings are cleared. Production
// can never be reset from here.

func (s *Server) handleResetPreview(w http.ResponseWriter, r *http.Request) {
	prof := s.vault.ActiveProfile()
	_, items := s.queue.Snapshot(prof.Name)
	pending := 0
	for _, it := range items {
		if it.Status == "pending" {
			pending++
		}
	}
	reason := s.resetRefusal(prof)
	writeJSON(w, http.StatusOK, map[string]any{
		"env":          prof.Name,
		"allowed":      reason == "",
		"reason":       reason,
		"stats":        s.vault.Stats(prof.Name),
		"queuePending": pending,
	})
}

// resetRefusal is why prof may not be reset ("" when it may): never prod, and never a profile that points at prod.
func (s *Server) resetRefusal(prof EnvProfile) string {
	if prof.Name == EnvProd {
		return "Production cannot be reset from Seed Studio."
	}
	return s.pointsAtProd(prof)
}

// pointsAtProd says how a dev or emulator profile was edited to use prod's project or API ("" when it does not): the name of a
// profile alone is not what keeps prod safe.
func (s *Server) pointsAtProd(prof EnvProfile) string {
	if prof.Name == EnvProd {
		return ""
	}
	_, profiles, _ := s.vault.Profiles()
	prodProf := profiles[EnvProd]
	if prodProf.ProjectID != "" && strings.EqualFold(strings.TrimSpace(prof.ProjectID), strings.TrimSpace(prodProf.ProjectID)) {
		return fmt.Sprintf("The %s profile uses production's project ID %q; fix it in Environment Settings first.", prof.Name, prodProf.ProjectID)
	}
	if u := normalizeURL(prodProf.APIURL); u != "" && normalizeURL(prof.APIURL) == u {
		return fmt.Sprintf("The %s profile points at production's API %q; fix it in Environment Settings first.", prof.Name, prodProf.APIURL)
	}
	return ""
}

// normalizeURL is a URL compared loosely: trimmed, lower case, without a trailing slash.
func normalizeURL(u string) string {
	return strings.TrimRight(strings.ToLower(strings.TrimSpace(u)), "/")
}

// handleReset checks the confirmation and starts the reset as a background job (one job at a time, so never during a
// sync); the dashboard follows it on GET /api/excel/sync/status like a sync, and closing the tab does not stop it.
func (s *Server) handleReset(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Confirm string `json:"confirm"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	prof := s.vault.ActiveProfile()
	if reason := s.resetRefusal(prof); reason != "" {
		writeJSON(w, http.StatusForbidden, map[string]any{"error": reason})
		return
	}
	if strings.TrimSpace(body.Confirm) != string(prof.Name) {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": fmt.Sprintf("Type %q to confirm the reset.", prof.Name)})
		return
	}
	job, ctx, err := s.startJob(jobReset, prof.Name, false)
	if err != nil {
		writeJSON(w, http.StatusConflict, map[string]any{"error": err.Error()})
		return
	}
	go func() {
		defer job.cancel()
		s.runReset(ctx, prof, job.add)
		job.finish()
	}()
	writeJSON(w, http.StatusAccepted, job.snapshot(0))
}

// runReset deletes every vault account of prof's environment and, once none is left, forgets the environment's
// mappings. A cancel stops before the next account; the accounts already deleted stay deleted.
func (s *Server) runReset(ctx context.Context, prof EnvProfile, emit func(SyncEvent)) {
	logEvt := func(key, status, msg string) {
		emit(SyncEvent{Timestamp: time.Now().Format("15:04:05"), Sheet: "Reset", Key: key, Status: status, Message: msg})
	}
	cancelled := s.queue.CancelPendingForEnv(prof.Name)
	logEvt("queue", "ok", fmt.Sprintf("cancelled %d pending queue item(s)", cancelled))

	failed := 0
	for _, acc := range s.vault.ListAccounts(prof.Name) {
		if ctx.Err() != nil {
			logEvt("reset", "error", "reset cancelled; the accounts deleted so far stay deleted, run it again for the rest")
			return
		}
		if err := s.deleteSeedAccount(ctx, prof, acc); err != nil {
			failed++
			logEvt(acc.AccountKey, "error", err.Error())
			continue
		}
		logEvt(acc.AccountKey, "ok", "account deletion requested; the API removes its content within a few minutes")
	}

	// Keep the mappings while any account is left, so a retry still knows what is there.
	if failed > 0 {
		logEvt("vault", "error", fmt.Sprintf("%d account(s) could not be deleted; the vault keeps this environment's mappings so you can run the reset again", failed))
		return
	}
	if err := s.vault.ResetEnv(prof.Name); err != nil {
		logEvt("vault", "error", err.Error())
		return
	}
	logEvt("vault", "ok", "cleared this environment's accounts, communities, lists, posts and articles")
}

// deleteSeedAccount asks the API to delete one vault account and drops it from the vault. An account that was never
// provisioned (no UID) only leaves the vault.
func (s *Server) deleteSeedAccount(ctx context.Context, prof EnvProfile, acc VaultAccount) error {
	if acc.UID != "" {
		pc, err := s.auth.ClientFor(ctx, prof, acc.AccountKey)
		if err != nil {
			return fmt.Errorf("sign in: %w", err)
		}
		if _, err := pc.Identity.DeleteAccount(ctx, connect.NewRequest(&identityv1.DeleteAccountRequest{
			IdempotencyKey: deterministicIdempotencyKey(prof.Name, "delete_account", acc.UID),
		})); err != nil {
			return fmt.Errorf("DeleteAccount: %w", err)
		}
	}
	return s.vault.RemoveAccount(prof.Name, acc.AccountKey)
}
