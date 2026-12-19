package stories

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"golang.org/x/sync/singleflight"
)

// RDAP is the DomainAges implementation: a domain's registration date from its registry's RDAP service (RFC 9083),
// found through IANA's RDAP bootstrap file (RFC 9224). Both are public, keyless and free: no account or API key. Every
// answer is cached (a date for a day, an unknown or a failure for ten minutes), one lookup is bounded by Timeout, and
// the caller treats any error or unknown as "allowed" (the source rule fails open).
type RDAP struct {
	client       *http.Client
	bootstrapURL string
	timeout      time.Duration
	now          func() time.Time

	// flight collapses concurrent lookups of one domain, and concurrent bootstrap fetches, into one request each.
	flight singleflight.Group

	mu       sync.Mutex
	bases    map[string]string // tld -> RDAP base URL
	basesExp time.Time
	// basesFailUntil: after a failed bootstrap fetch, lookups fail fast (no request) until then.
	basesFailUntil time.Time
	cache          map[string]rdapEntry
	maxCached      int
}

type rdapEntry struct {
	at      time.Time
	ok      bool
	expires time.Time
}

// IANABootstrapURL is IANA's RDAP bootstrap file for domain names.
const IANABootstrapURL = "https://data.iana.org/rdap/dns.json"

const (
	rdapTimeout     = 2 * time.Second
	rdapKnownTTL    = 24 * time.Hour
	rdapUnknownTTL  = 10 * time.Minute
	rdapBodyLimit   = 1 << 20
	rdapMaxCached   = 10_000
	rdapBootstrapOK = 24 * time.Hour
	// rdapBootstrapRetry is how long a failed bootstrap fetch is remembered (lookups fail fast meanwhile).
	rdapBootstrapRetry = time.Minute
	// rdapMaxRedirects bounds the redirects one RDAP request follows, all on the host it was sent to.
	rdapMaxRedirects = 3
)

// errRDAPBootstrapDown is a lookup's answer while a failed bootstrap fetch is remembered.
var errRDAPBootstrapDown = errors.New("stories: rdap: bootstrap unavailable")

// errRDAPRedirect refuses a redirect off the RDAP host the request was sent to (or past rdapMaxRedirects).
var errRDAPRedirect = errors.New("stories: rdap: redirect refused")

// NewRDAP builds the lookup. client nil uses a client with the lookup timeout; bootstrapURL "" uses IANABootstrapURL.
func NewRDAP(client *http.Client, bootstrapURL string) *RDAP {
	if client == nil {
		client = &http.Client{Timeout: rdapTimeout}
	}
	// A registry answer may redirect only on its own host, a few times: the lookup never wanders off to another site.
	c := *client
	c.CheckRedirect = func(req *http.Request, via []*http.Request) error {
		if len(via) > rdapMaxRedirects || req.URL.Scheme != "https" || req.URL.Host != via[0].URL.Host {
			return errRDAPRedirect
		}
		return nil
	}
	client = &c
	if bootstrapURL == "" {
		bootstrapURL = IANABootstrapURL
	}
	return &RDAP{client: client, bootstrapURL: bootstrapURL, timeout: rdapTimeout, now: time.Now, cache: map[string]rdapEntry{}, maxCached: rdapMaxCached}
}

var _ DomainAges = (*RDAP)(nil)

// RegisteredAt implements DomainAges for a root domain (RootDomain's output).
func (r *RDAP) RegisteredAt(ctx context.Context, domain string) (time.Time, bool, error) {
	domain = strings.ToLower(strings.TrimSuffix(domain, "."))
	if domain == "" || !strings.Contains(domain, ".") {
		return time.Time{}, false, nil
	}
	now := r.now()
	r.mu.Lock()
	if e, hit := r.cache[domain]; hit && now.Before(e.expires) {
		r.mu.Unlock()
		return e.at, e.ok, nil
	}
	r.mu.Unlock()

	// Concurrent callers for one domain share one lookup. It runs on its own deadline (not the first caller's
	// cancellation), still bounded by r.timeout.
	v, err, _ := r.flight.Do("d:"+domain, func() (any, error) {
		lctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), r.timeout)
		defer cancel()
		at, ok, err := r.lookup(lctx, domain)
		ttl := rdapUnknownTTL
		if ok {
			ttl = rdapKnownTTL
		}
		r.mu.Lock()
		if len(r.cache) >= r.maxCached {
			r.evictLocked(now)
		}
		r.cache[domain] = rdapEntry{at: at, ok: ok, expires: now.Add(ttl)}
		r.mu.Unlock()
		return rdapEntry{at: at, ok: ok}, err
	})
	e, _ := v.(rdapEntry)
	return e.at, e.ok, err
}

// evictLocked makes room in a full cache (r.mu held): expired entries go first, then single entries (map order, so
// effectively random) until one slot is free. It never empties the cache, so a burst of new domains can't make every
// known registration date be looked up again (Full Story audit P3-11).
func (r *RDAP) evictLocked(now time.Time) {
	for d, e := range r.cache {
		if !now.Before(e.expires) {
			delete(r.cache, d)
		}
	}
	for d := range r.cache {
		if len(r.cache) < r.maxCached {
			return
		}
		delete(r.cache, d)
	}
}

func (r *RDAP) lookup(ctx context.Context, domain string) (time.Time, bool, error) {
	base, err := r.base(ctx, domain[strings.LastIndexByte(domain, '.')+1:])
	if err != nil || base == "" {
		return time.Time{}, false, err
	}
	var doc struct {
		Events []struct {
			Action string `json:"eventAction"`
			Date   string `json:"eventDate"`
		} `json:"events"`
	}
	status, err := r.getJSON(ctx, strings.TrimSuffix(base, "/")+"/domain/"+url.PathEscape(domain), &doc)
	if status == http.StatusNotFound {
		return time.Time{}, false, nil
	}
	if err != nil {
		return time.Time{}, false, err
	}
	for _, e := range doc.Events {
		if e.Action == "registration" {
			if at, perr := time.Parse(time.RFC3339, e.Date); perr == nil {
				return at, true, nil
			}
		}
	}
	return time.Time{}, false, nil
}

// base is the RDAP base URL of tld from the cached bootstrap file ("" when the registry runs no RDAP service).
func (r *RDAP) base(ctx context.Context, tld string) (string, error) {
	r.mu.Lock()
	if r.bases != nil && r.now().Before(r.basesExp) {
		b := r.bases[tld]
		r.mu.Unlock()
		return b, nil
	}
	if r.now().Before(r.basesFailUntil) {
		r.mu.Unlock()
		return "", errRDAPBootstrapDown
	}
	r.mu.Unlock()
	v, err, _ := r.flight.Do("bootstrap", func() (any, error) { return r.fetchBases(ctx) })
	if err != nil {
		return "", err
	}
	return v.(map[string]string)[tld], nil
}

// fetchBases downloads and caches the bootstrap file (one fetch however many lookups wait on it); a failure is
// remembered for rdapBootstrapRetry so lookups fail fast instead of each fetching it again.
func (r *RDAP) fetchBases(ctx context.Context) (map[string]string, error) {
	var doc struct {
		Services [][][]string `json:"services"`
	}
	if _, err := r.getJSON(ctx, r.bootstrapURL, &doc); err != nil {
		r.mu.Lock()
		r.basesFailUntil = r.now().Add(rdapBootstrapRetry)
		r.mu.Unlock()
		return nil, err
	}
	bases := map[string]string{}
	for _, svc := range doc.Services {
		if len(svc) < 2 {
			continue
		}
		var base string
		for _, u := range svc[1] {
			if strings.HasPrefix(u, "https://") {
				base = u
				break
			}
		}
		if base == "" {
			continue
		}
		for _, t := range svc[0] {
			bases[strings.ToLower(t)] = base
		}
	}
	r.mu.Lock()
	r.bases, r.basesExp = bases, r.now().Add(rdapBootstrapOK)
	r.mu.Unlock()
	return bases, nil
}

var errRDAPStatus = errors.New("stories: rdap: unexpected status")

func (r *RDAP) getJSON(ctx context.Context, u string, out any) (int, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, u, nil)
	if err != nil {
		return 0, err
	}
	req.Header.Set("Accept", "application/rdap+json, application/json")
	resp, err := r.client.Do(req)
	if err != nil {
		return 0, fmt.Errorf("stories: rdap: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return resp.StatusCode, fmt.Errorf("%w %d", errRDAPStatus, resp.StatusCode)
	}
	if err := json.NewDecoder(io.LimitReader(resp.Body, rdapBodyLimit)).Decode(out); err != nil {
		return resp.StatusCode, fmt.Errorf("stories: rdap: decode: %w", err)
	}
	return resp.StatusCode, nil
}
