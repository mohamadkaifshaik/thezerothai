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
	env := s.vault.ActiveEnv()
	_, items := s.queue.Snapshot(env)
	pending := 0
	for _, it := range items {
		if it.Status == "pending" {
			pending++
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"env":          env,
		"allowed":      env != EnvProd,
		"stats":        s.vault.Stats(env),
		"queuePending": pending,
	})
}

func (s *Server) handleReset(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Confirm string `json:"confirm"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	prof := s.vault.ActiveProfile()
	if prof.Name == EnvProd {
		writeJSON(w, http.StatusForbidden, map[string]any{"error": "Production cannot be reset from Seed Studio."})
		return
	}
	if strings.TrimSpace(body.Confirm) != string(prof.Name) {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": fmt.Sprintf("Type %q to confirm the reset.", prof.Name)})
		return
	}
	if job := s.currentJob(); job != nil && job.running() {
		writeJSON(w, http.StatusConflict, map[string]any{"error": "A sync is running; wait for it or cancel it first."})
		return
	}

	cancelled := s.queue.CancelPendingForEnv(prof.Name)
	var events []SyncEvent
	logEvt := func(key, status, msg string) {
		events = append(events, SyncEvent{Timestamp: time.Now().Format("15:04:05"), Sheet: "Reset", Key: key, Status: status, Message: msg})
	}
	logEvt("queue", "ok", fmt.Sprintf("cancelled %d pending queue item(s)", cancelled))

	failed := 0
	for _, acc := range s.vault.ListAccounts(prof.Name) {
		if err := s.deleteSeedAccount(r.Context(), prof, acc); err != nil {
			failed++
			logEvt(acc.AccountKey, "error", err.Error())
			continue
		}
		logEvt(acc.AccountKey, "ok", "account deletion requested; the API removes its content within a few minutes")
	}

	// Keep the mappings while any account is left, so a retry still knows what is there.
	if failed == 0 {
		if err := s.vault.ResetEnv(prof.Name); err != nil {
			writeJSON(w, http.StatusInternalServerError, map[string]any{"error": err.Error(), "events": events})
			return
		}
		logEvt("vault", "ok", "cleared this environment's accounts, communities, lists, posts and articles")
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"events": events,
		"failed": failed,
		"stats":  s.vault.Stats(prof.Name),
	})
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
