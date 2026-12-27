package waitlist

import (
	"encoding/json"
	"errors"
	"html/template"
	"log/slog"
	"mime"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// maxBodyBytes caps a signup request body; the real form is well under 300 bytes.
const maxBodyBytes = 2 << 10

// Limiter is the token-bucket seam (ratelimit.Limiter satisfies it).
type Limiter interface {
	Allow(key string) (bool, time.Duration)
}

// HandlerDeps configures Handler.
type HandlerDeps struct {
	Store Store
	// AllowedOrigins are the exact origins (scheme://host[:port]) a browser may submit from. Empty allows any origin
	// (ENV=local only; apiserver always passes the site origins).
	AllowedOrigins []string
	// ClientKey returns the rate-limit key for a request (the caller's IP budget key); ok=false skips the per-IP limits.
	ClientKey func(r *http.Request) (key string, ok bool)
	// PerIP limits signups per client (burst); PerIPDaily is a longer window; Global caps all signups on this
	// instance so a distributed flood cannot burn the Firestore free-tier write quota. Nil limiters are skipped.
	PerIP, PerIPDaily, Global Limiter
	Log                       *slog.Logger
	Now                       func() time.Time
}

// Handler serves POST /waitlist.
type Handler struct {
	d       HandlerDeps
	origins map[string]bool
}

// NewHandler builds the handler.
func NewHandler(d HandlerDeps) *Handler {
	if d.Now == nil {
		d.Now = time.Now
	}
	if d.Log == nil {
		d.Log = slog.Default()
	}
	o := map[string]bool{}
	for _, s := range d.AllowedOrigins {
		if s = strings.TrimRight(strings.TrimSpace(s), "/"); s != "" {
			o[strings.ToLower(s)] = true
		}
	}
	return &Handler{d: d, origins: o}
}

// request is the JSON body the landing page sends.
type request struct {
	Email    string `json:"email"`
	Platform string `json:"platform"`
	Source   string `json:"source"`
	// Website is a honeypot: the field is hidden from people, so a filled value means a bot.
	Website string `json:"website"`
}

// Response codes the landing page maps to copy.
const (
	codeSubscribed        = "subscribed"
	codeAlreadySubscribed = "already_subscribed"
	codeInvalidEmail      = "invalid_email"
	codeInvalidPlatform   = "invalid_platform"
	codeBadRequest        = "bad_request"
	codeForbidden         = "forbidden_origin"
	codeRateLimited       = "rate_limited"
	codeUnavailable       = "unavailable"
)

type response struct {
	Status   string `json:"status"`
	Platform string `json:"platform,omitempty"`
}

func (h *Handler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")
	if r.URL.Path != "/waitlist" {
		http.NotFound(w, r)
		return
	}
	if r.Method != http.MethodPost {
		w.Header().Set("Allow", http.MethodPost)
		writeJSON(w, http.StatusMethodNotAllowed, response{Status: codeBadRequest})
		return
	}
	if !h.originAllowed(r) {
		writeJSON(w, http.StatusForbidden, response{Status: codeForbidden})
		return
	}
	// The page's script sends JSON; without scripts the form posts itself and a person reads the answer.
	reply, form := writeJSON, false
	switch ct, _, _ := mime.ParseMediaType(r.Header.Get("Content-Type")); ct {
	case "application/json":
	case "application/x-www-form-urlencoded":
		reply, form = writePage, true
	default:
		writeJSON(w, http.StatusUnsupportedMediaType, response{Status: codeBadRequest})
		return
	}
	if key, ok := h.clientKey(r); ok {
		for _, l := range []Limiter{h.d.PerIP, h.d.PerIPDaily} {
			if l == nil {
				continue
			}
			if allowed, wait := l.Allow(key); !allowed {
				h.rateLimited(w, wait, reply)
				return
			}
		}
	}

	req, err := decode(w, r, form)
	if err != nil {
		reply(w, http.StatusBadRequest, response{Status: codeBadRequest})
		return
	}
	platform, ok := ParsePlatform(req.Platform)
	email, emailErr := NormalizeEmail(req.Email)
	if req.Website != "" {
		// Honeypot hit: answer exactly like a success so the bot learns nothing, store nothing.
		p := platform
		if !ok {
			p = Both
		}
		reply(w, http.StatusOK, response{Status: codeSubscribed, Platform: string(p)})
		return
	}
	if emailErr != nil {
		reply(w, http.StatusBadRequest, response{Status: codeInvalidEmail})
		return
	}
	if !ok {
		reply(w, http.StatusBadRequest, response{Status: codeInvalidPlatform})
		return
	}
	if h.d.Global != nil {
		if allowed, wait := h.d.Global.Allow("global"); !allowed {
			h.rateLimited(w, wait, reply)
			return
		}
	}
	out, err := h.d.Store.Join(r.Context(), Signup{Email: email, Platform: platform, Source: NormalizeSource(req.Source)}, h.d.Now().UTC())
	if err != nil {
		if !errors.Is(err, r.Context().Err()) {
			h.d.Log.ErrorContext(r.Context(), "waitlist join failed", "doc_hash", docHash(email), "err", logger.ScrubErr(err, DocID(email)).Error())
		}
		reply(w, http.StatusServiceUnavailable, response{Status: codeUnavailable})
		return
	}
	code, st := codeAlreadySubscribed, http.StatusOK
	if out.Created {
		code, st = codeSubscribed, http.StatusCreated
		h.d.Log.InfoContext(r.Context(), "waitlist signup", "doc_hash", docHash(email), "platform", out.Platform)
	}
	reply(w, st, response{Status: code, Platform: string(out.Platform)})
}

// docHash is the log pseudonym of a signup: keyed, because DocID is a plain hash and anyone can hash an address they know.
func docHash(email string) string { return logger.HashUID(DocID(email)) }

func decode(w http.ResponseWriter, r *http.Request, form bool) (request, error) {
	r.Body = http.MaxBytesReader(w, r.Body, maxBodyBytes)
	if form {
		if err := r.ParseForm(); err != nil {
			return request{}, err
		}
		f := r.PostForm
		return request{Email: f.Get("email"), Platform: f.Get("platform"), Source: f.Get("source"), Website: f.Get("website")}, nil
	}
	var req request
	dec := json.NewDecoder(r.Body)
	dec.DisallowUnknownFields()
	err := dec.Decode(&req)
	return req, err
}

func (h *Handler) clientKey(r *http.Request) (string, bool) {
	if h.d.ClientKey == nil {
		return "", false
	}
	return h.d.ClientKey(r)
}

func (h *Handler) originAllowed(r *http.Request) bool {
	if len(h.origins) == 0 {
		return true
	}
	origin := r.Header.Get("Origin")
	if origin == "" {
		// Browsers always send Origin on a cross- or same-origin fetch POST; fall back to Referer for older ones.
		ref, err := url.Parse(r.Header.Get("Referer"))
		if err != nil || ref.Scheme == "" || ref.Host == "" {
			return false
		}
		origin = ref.Scheme + "://" + ref.Host
	}
	return h.origins[strings.ToLower(strings.TrimRight(origin, "/"))]
}

func (h *Handler) rateLimited(w http.ResponseWriter, wait time.Duration, reply func(http.ResponseWriter, int, response)) {
	w.Header().Set("Retry-After", strconv.Itoa(int(wait.Seconds())+1))
	reply(w, http.StatusTooManyRequests, response{Status: codeRateLimited})
}

func writeJSON(w http.ResponseWriter, status int, v response) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

// pageText is what a person who sent the form without scripts reads, by response code.
var pageText = map[string]string{
	codeSubscribed:        "You are on the list. We will write once, when the app is out.",
	codeAlreadySubscribed: "You were already on the list. We will write once, when the app is out.",
	codeInvalidEmail:      "That email address does not look right. Go back and check it.",
	codeRateLimited:       "Too many tries. Please wait a little and try again.",
}

var page = template.Must(template.New("waitlist").Parse(`<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Dzeroth waitlist</title>
<style>body{font:18px/1.5 system-ui,sans-serif;max-width:32rem;margin:20vh auto 0;padding:0 1rem}</style></head>
<body><p>{{.}}</p><p><a href="/#waitlist">Back to Dzeroth</a></p></body></html>
`))

func writePage(w http.ResponseWriter, status int, v response) {
	text, ok := pageText[v.Status]
	if !ok {
		text = "That did not work. Please go back and try again."
	}
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.Header().Set("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'")
	w.WriteHeader(status)
	_ = page.Execute(w, text)
}
