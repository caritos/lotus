// Package config loads runtime configuration from environment variables.
package config

import (
	"errors"
	"fmt"
	"net/netip"
	"net/url"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Config is the runtime configuration. Defaults live in Load; web/deploy/.env.example documents them.
type Config struct {
	Addr          string
	DataDir       string
	PublicOrigin  string
	SessionSecret string
	Env           string
	SecureCookies bool
	TrustedProxy  string
	SessionTTL    time.Duration
}

// Load reads configuration through getenv (os.Getenv in production).
// In production it refuses to return a config without SESSION_SECRET and PUBLIC_ORIGIN.
func Load(getenv func(string) string) (Config, error) {
	str := func(key, def string) string {
		if v := getenv(key); v != "" {
			return v
		}
		return def
	}
	c := Config{
		Addr:          str("ADDR", ":8080"),
		DataDir:       str("DATA_DIR", "."),
		PublicOrigin:  strings.TrimSpace(getenv("PUBLIC_ORIGIN")),
		SessionSecret: getenv("SESSION_SECRET"),
		Env:           str("APP_ENV", "development"),
		TrustedProxy:  getenv("TRUSTED_PROXY"),
	}
	if c.PublicOrigin != "" {
		o, err := NormalizeOrigin(c.PublicOrigin)
		if err != nil {
			return Config{}, fmt.Errorf("config: PUBLIC_ORIGIN must be a bare origin such as https://example.com (scheme and host, optional port, nothing else), got %q: %w", c.PublicOrigin, err)
		}
		c.PublicOrigin = o
	}
	if c.Env != "development" && c.Env != "production" {
		return Config{}, fmt.Errorf("config: APP_ENV must be development or production, got %q", c.Env)
	}
	c.SecureCookies = c.Env == "production"
	if v := getenv("SECURE_COOKIES"); v != "" {
		b, err := strconv.ParseBool(v)
		if err != nil {
			return Config{}, fmt.Errorf("config: SECURE_COOKIES: %w", err)
		}
		c.SecureCookies = b
	}
	if _, err := ParseTrustedProxy(c.TrustedProxy); err != nil {
		return Config{}, fmt.Errorf("config: TRUSTED_PROXY: %w", err)
	}
	c.SessionTTL = 30 * 24 * time.Hour
	if v := getenv("SESSION_TTL"); v != "" {
		d, err := time.ParseDuration(v)
		if err != nil {
			return Config{}, fmt.Errorf("config: SESSION_TTL: %w", err)
		}
		if d <= 0 {
			return Config{}, fmt.Errorf("config: SESSION_TTL must be positive, got %s", v)
		}
		c.SessionTTL = d
	}
	if c.Env == "production" {
		if c.SessionSecret == "" {
			return Config{}, fmt.Errorf("config: SESSION_SECRET is required when APP_ENV=production; set it in the server .env to a long random value, for example the output of: openssl rand -hex 32")
		}
		if c.PublicOrigin == "" {
			return Config{}, fmt.Errorf("config: PUBLIC_ORIGIN is required when APP_ENV=production; set it in the server .env to the site's public origin, for example https://app.example.com")
		}
	}
	return c, nil
}

// NormalizeOrigin validates an http(s) origin and returns it in the form browsers
// send in the Origin header: lowercase scheme and host, no default port (:80 for
// http, :443 for https), no trailing slash. Paths, queries, fragments and user
// info are rejected; a single trailing "/" is tolerated.
func NormalizeOrigin(raw string) (string, error) {
	if strings.ContainsAny(raw, "?#") {
		if strings.Contains(raw, "#") {
			return "", errors.New("a fragment is not allowed")
		}
		return "", errors.New("a query is not allowed")
	}
	u, err := url.Parse(raw)
	if err != nil {
		return "", err
	}
	scheme := strings.ToLower(u.Scheme)
	if scheme != "http" && scheme != "https" {
		return "", errors.New("the scheme must be http or https")
	}
	if u.Opaque != "" || u.Hostname() == "" {
		return "", errors.New("a host is required")
	}
	if u.User != nil {
		return "", errors.New("user info is not allowed")
	}
	if u.Path != "" && u.Path != "/" {
		return "", errors.New("a path is not allowed")
	}
	host := strings.ToLower(u.Host)
	port := u.Port()
	if port != "" {
		n, err := strconv.Atoi(port)
		if err != nil || n < 1 || n > 65535 {
			return "", fmt.Errorf("invalid port %q", port)
		}
		// Browsers send the port without leading zeros; a value they never
		// send would fail every same-origin check.
		if port[0] == '0' {
			return "", fmt.Errorf("port %q has leading zeros; write %d", port, n)
		}
	}
	if strings.HasPrefix(u.Host, "[") {
		if err := canonicalIPv6(strings.ToLower(u.Hostname())); err != nil {
			return "", err
		}
	}
	host = strings.TrimSuffix(host, ":")
	if (scheme == "http" && port == "80") || (scheme == "https" && port == "443") {
		host = strings.TrimSuffix(host, ":"+port)
	}
	return scheme + "://" + host, nil
}

// canonicalIPv6 accepts an IPv6 host only in the form browsers send in Origin
// (RFC 5952: lowercase, zeros compressed), so the same-origin check can match.
// A zone or an IPv4-mapped address (which browsers write in hex) is refused.
func canonicalIPv6(h string) error {
	a, err := netip.ParseAddr(h)
	switch {
	case err != nil || !a.Is6():
		return fmt.Errorf("invalid IPv6 host %q", h)
	case a.Zone() != "":
		return fmt.Errorf("IPv6 host %q has a zone, which browsers do not send", h)
	case a.Is4In6():
		return fmt.Errorf("IPv4-mapped IPv6 host %q is not allowed; use the IPv4 address", h)
	case a.String() != h:
		return fmt.Errorf("IPv6 host %q is not in the form browsers send; write [%s]", h, a.String())
	}
	return nil
}

// DBPath is the SQLite database file.
func (c Config) DBPath() string { return filepath.Join(c.DataDir, "db", "app.db") }

// LogPath is the application log file.
func (c Config) LogPath() string { return filepath.Join(c.DataDir, "logs", "app.log") }

// StorageDir holds uploaded files.
func (c Config) StorageDir() string { return filepath.Join(c.DataDir, "storage") }

// BackupDir holds database snapshots.
func (c Config) BackupDir() string { return filepath.Join(c.DataDir, "backups") }

// ParseTrustedProxy parses a comma-separated list of CIDRs or single IPs.
// An empty string means no trusted proxies.
func ParseTrustedProxy(s string) ([]netip.Prefix, error) {
	var out []netip.Prefix
	for _, part := range strings.Split(s, ",") {
		part = strings.TrimSpace(part)
		if part == "" {
			continue
		}
		if p, err := netip.ParsePrefix(part); err == nil {
			out = append(out, netip.PrefixFrom(p.Addr().Unmap(), unmapBits(p)).Masked())
			continue
		}
		a, err := netip.ParseAddr(part)
		if err != nil {
			return nil, fmt.Errorf("invalid CIDR or IP %q", part)
		}
		a = a.Unmap()
		out = append(out, netip.PrefixFrom(a, a.BitLen()))
	}
	return out, nil
}

// unmapBits converts the prefix length of an IPv4-mapped IPv6 prefix to IPv4 terms.
func unmapBits(p netip.Prefix) int {
	if p.Addr().Is4In6() {
		return max(p.Bits()-96, 0)
	}
	return p.Bits()
}
