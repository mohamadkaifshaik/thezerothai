package apiserver

import (
	"log/slog"
	"net/http"
)

// billingWebhookOutcome names a RevenueCat webhook response for the billing_webhook log line and the
// billing_webhook_failed log metric (infra/terraform/modules/monitoring). Premium audit P1-2: before this, a webhook
// refused for a rotated secret or a wrong app ID left no trace while RevenueCat retried for about 80 minutes and gave up.
func billingWebhookOutcome(status int) string {
	switch status {
	case http.StatusOK:
		return "accepted"
	case http.StatusUnauthorized:
		return "unauthorized"
	case http.StatusBadRequest:
		return "rejected"
	case http.StatusRequestEntityTooLarge:
		return "too_large"
	case http.StatusMethodNotAllowed:
		return "method_not_allowed"
	case http.StatusServiceUnavailable:
		return "unavailable"
	default:
		return "other"
	}
}

// withBillingWebhookLog writes one billing_webhook line per delivery after the handler answers: the outcome and the
// status only. Never the body, headers, event or customer IDs. Accepted deliveries are INFO, everything else WARN.
func withBillingWebhookLog(next http.Handler, log *slog.Logger) http.Handler {
	if log == nil {
		log = slog.Default()
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		rec := &statusRecorder{header: http.Header{}}
		next.ServeHTTP(rec, r)
		status := rec.statusCode()
		rec.replay(w)
		level := slog.LevelWarn
		if status == http.StatusOK {
			level = slog.LevelInfo
		}
		log.LogAttrs(r.Context(), level, "billing_webhook",
			slog.String("outcome", billingWebhookOutcome(status)), slog.Int("status", status))
	})
}
