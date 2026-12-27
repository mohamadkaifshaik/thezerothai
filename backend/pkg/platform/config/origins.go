package config

import (
	"fmt"
	"net/mail"
	"net/url"
	"strings"
)

// checkOrigin refuses, outside local, an origin a deployed API must not trust: anything but https://host[:port], without a
// wildcard, path or credentials. dev also takes http://localhost and http://127.0.0.1, for a web app run on a laptop against it.
func checkOrigin(env, key, origin string) error {
	if env == "local" {
		return nil
	}
	u, err := url.Parse(origin)
	if err != nil || u.Host == "" || u.User != nil || u.Path != "" || u.RawQuery != "" || u.Fragment != "" || strings.Contains(origin, "*") {
		return fmt.Errorf("config: %s has %q, which is not an origin (https://host, no path, no wildcard) in env %q", key, origin, env)
	}
	host := u.Hostname()
	loopback := host == "localhost" || host == "127.0.0.1"
	if u.Scheme == "https" && !loopback || env == "dev" && loopback && (u.Scheme == "http" || u.Scheme == "https") {
		return nil
	}
	return fmt.Errorf("config: %s has %q: env %q needs https and a public host", key, origin, env)
}

// checkHTTPSURL refuses, outside local, a setting that is not an https URL.
func checkHTTPSURL(env, key, value string) error {
	if env == "local" {
		return nil
	}
	if u, err := url.Parse(value); err != nil || u.Scheme != "https" || u.Host == "" || u.User != nil {
		return fmt.Errorf("config: %s must be an https URL in env %q (got %q)", key, env, value)
	}
	return nil
}

// checkEmails refuses an entry that is not a bare address: it could never match a caller, which would show only as every
// scheduled job and Pub/Sub delivery being refused.
func checkEmails(key string, emails []string) error {
	for _, e := range emails {
		if a, err := mail.ParseAddress(e); err != nil || a.Address != e {
			return fmt.Errorf("config: %s has an entry that is not an email address", key)
		}
	}
	return nil
}
