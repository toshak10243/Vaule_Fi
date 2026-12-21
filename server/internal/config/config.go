package config

import (
	"errors"
	"fmt"
	"net/url"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/joho/godotenv"
)

const (
	EnvDevelopment = "development"
	EnvTest        = "test"
	EnvStaging     = "staging"
	EnvProduction  = "production"
)

// Config holds validated, typed runtime configuration for the ValuFi API server.
// Sensitive fields (such as DatabaseURL) must never be logged or serialized.
type Config struct {
	AppName string
	AppEnv  string
	GinMode string

	Port     int
	LogLevel string

	DatabaseURL       string
	DBMaxConns        int32
	DBMinConns        int32
	DBMaxConnLifetime time.Duration
	DBMaxConnIdleTime time.Duration
	DBConnectTimeout  time.Duration
	DBHealthTimeout   time.Duration

	HTTPReadHeaderTimeout time.Duration
	HTTPReadTimeout       time.Duration
	HTTPWriteTimeout      time.Duration
	HTTPIdleTimeout       time.Duration
	HTTPShutdownTimeout   time.Duration

	AllowedOrigins []string

	// P1 Module B: Email OTP & verification policy (never log OTPHMACSecret).
	OTPHMACSecret         string
	OTPLength             int
	OTPExpiry             time.Duration
	OTPResendCooldown     time.Duration
	OTPMaxAttempts        int
	OTPRateLimitEmailHour int
	OTPRateLimitIPHour    int
	EmailProvider         string
	EmailSendTimeout      time.Duration

	// SMTP provider configuration (SMTPPass must never be logged or serialized).
	SMTPHost    string
	SMTPPort    int
	SMTPTLSMode string
	SMTPUser    string
	SMTPPass    string
	SMTPFrom    string

	// P1 Module C: Session & JWT configuration (JWTSigningSecret must never be logged).
	JWTSigningSecret string
	AccessTokenTTL   time.Duration
	RefreshTokenTTL  time.Duration
	RefreshIdleTTL   time.Duration
}

// Load loads optional .env variables (without overriding already-set process env vars),
// parses typed configuration, and validates it.
func Load() (Config, error) {
	// Load .env if present; ignore missing file so container/CI environments work without it.
	if err := godotenv.Load(); err != nil && !errors.Is(err, os.ErrNotExist) {
		return Config{}, fmt.Errorf("load .env file: %w", err)
	}

	return LoadFromLookup(os.LookupEnv)
}

// LoadFromLookup parses and validates configuration using the supplied lookup function.
func LoadFromLookup(lookup func(string) (string, bool)) (Config, error) {
	get := func(key string) string {
		if lookup == nil {
			return ""
		}
		v, ok := lookup(key)
		if !ok {
			return ""
		}
		return strings.TrimSpace(v)
	}

	appEnv := strings.ToLower(get("APP_ENV"))
	if appEnv == "" {
		appEnv = EnvDevelopment
	}

	appName := get("APP_NAME")
	if appName == "" {
		appName = "ValuFi API"
	}

	ginMode := strings.ToLower(get("GIN_MODE"))
	if ginMode == "" {
		switch appEnv {
		case EnvProduction, EnvStaging:
			ginMode = "release"
		case EnvTest:
			ginMode = "test"
		default:
			ginMode = "debug"
		}
	}

	logLevel := strings.ToLower(get("LOG_LEVEL"))
	if logLevel == "" {
		if appEnv == EnvDevelopment {
			logLevel = "debug"
		} else {
			logLevel = "info"
		}
	}

	var errs []error

	port, err := parseIntDefault(get("PORT"), 8080, "PORT")
	if err != nil {
		errs = append(errs, err)
	}

	dbMaxConns, err := parseIntDefault(get("DB_MAX_CONNS"), 10, "DB_MAX_CONNS")
	if err != nil {
		errs = append(errs, err)
	}
	dbMinConns, err := parseIntDefault(get("DB_MIN_CONNS"), 1, "DB_MIN_CONNS")
	if err != nil {
		errs = append(errs, err)
	}

	dbMaxConnLifetime, err := parseDurationDefault(get("DB_MAX_CONN_LIFETIME"), time.Hour, "DB_MAX_CONN_LIFETIME")
	if err != nil {
		errs = append(errs, err)
	}
	dbMaxConnIdleTime, err := parseDurationDefault(get("DB_MAX_CONN_IDLE_TIME"), 30*time.Minute, "DB_MAX_CONN_IDLE_TIME")
	if err != nil {
		errs = append(errs, err)
	}
	dbConnectTimeout, err := parseDurationDefault(get("DB_CONNECT_TIMEOUT"), 5*time.Second, "DB_CONNECT_TIMEOUT")
	if err != nil {
		errs = append(errs, err)
	}
	dbHealthTimeout, err := parseDurationDefault(get("DB_HEALTH_TIMEOUT"), 2*time.Second, "DB_HEALTH_TIMEOUT")
	if err != nil {
		errs = append(errs, err)
	}

	readHeaderTimeout, err := parseDurationDefault(get("HTTP_READ_HEADER_TIMEOUT"), 5*time.Second, "HTTP_READ_HEADER_TIMEOUT")
	if err != nil {
		errs = append(errs, err)
	}
	readTimeout, err := parseDurationDefault(get("HTTP_READ_TIMEOUT"), 15*time.Second, "HTTP_READ_TIMEOUT")
	if err != nil {
		errs = append(errs, err)
	}
	writeTimeout, err := parseDurationDefault(get("HTTP_WRITE_TIMEOUT"), 15*time.Second, "HTTP_WRITE_TIMEOUT")
	if err != nil {
		errs = append(errs, err)
	}
	idleTimeout, err := parseDurationDefault(get("HTTP_IDLE_TIMEOUT"), 60*time.Second, "HTTP_IDLE_TIMEOUT")
	if err != nil {
		errs = append(errs, err)
	}
	shutdownTimeout, err := parseDurationDefault(get("HTTP_SHUTDOWN_TIMEOUT"), 10*time.Second, "HTTP_SHUTDOWN_TIMEOUT")
	if err != nil {
		errs = append(errs, err)
	}

	otpLength, err := parseIntDefault(get("OTP_LENGTH"), 6, "OTP_LENGTH")
	if err != nil {
		errs = append(errs, err)
	}
	otpExpiry, err := parseDurationDefault(get("OTP_EXPIRY"), 5*time.Minute, "OTP_EXPIRY")
	if err != nil {
		errs = append(errs, err)
	}
	otpCooldown, err := parseDurationDefault(get("OTP_RESEND_COOLDOWN"), 60*time.Second, "OTP_RESEND_COOLDOWN")
	if err != nil {
		errs = append(errs, err)
	}
	otpMaxAttempts, err := parseIntDefault(get("OTP_MAX_ATTEMPTS"), 5, "OTP_MAX_ATTEMPTS")
	if err != nil {
		errs = append(errs, err)
	}
	otpRateEmail, err := parseIntDefault(get("OTP_RATE_LIMIT_PER_EMAIL_HOUR"), 5, "OTP_RATE_LIMIT_PER_EMAIL_HOUR")
	if err != nil {
		errs = append(errs, err)
	}
	otpRateIP, err := parseIntDefault(get("OTP_RATE_LIMIT_PER_IP_HOUR"), 20, "OTP_RATE_LIMIT_PER_IP_HOUR")
	if err != nil {
		errs = append(errs, err)
	}
	emailSendTimeout, err := parseDurationDefault(get("EMAIL_SEND_TIMEOUT"), 5*time.Second, "EMAIL_SEND_TIMEOUT")
	if err != nil {
		errs = append(errs, err)
	}
	emailProvider := strings.ToLower(get("EMAIL_PROVIDER"))
	if emailProvider == "" && (appEnv == EnvDevelopment || appEnv == EnvTest) {
		emailProvider = "fake"
	}
	smtpPort, err := parseIntDefault(get("SMTP_PORT"), 587, "SMTP_PORT")
	if err != nil {
		errs = append(errs, err)
	}
	smtpTLSMode := strings.ToLower(get("SMTP_TLS_MODE"))
	if smtpTLSMode == "" {
		smtpTLSMode = "starttls"
	}

	accessTokenTTL, err := parseDurationDefault(get("ACCESS_TOKEN_TTL"), 15*time.Minute, "ACCESS_TOKEN_TTL")
	if err != nil {
		errs = append(errs, err)
	}
	refreshTokenTTL, err := parseDurationDefault(get("REFRESH_TOKEN_TTL"), 720*time.Hour, "REFRESH_TOKEN_TTL")
	if err != nil {
		errs = append(errs, err)
	}
	refreshIdleTTL, err := parseDurationDefault(get("REFRESH_IDLE_TTL"), 168*time.Hour, "REFRESH_IDLE_TTL")
	if err != nil {
		errs = append(errs, err)
	}

	cfg := Config{
		AppName:               appName,
		AppEnv:                appEnv,
		GinMode:               ginMode,
		Port:                  port,
		LogLevel:              logLevel,
		DatabaseURL:           get("DATABASE_URL"),
		DBMaxConns:            int32(dbMaxConns),
		DBMinConns:            int32(dbMinConns),
		DBMaxConnLifetime:     dbMaxConnLifetime,
		DBMaxConnIdleTime:     dbMaxConnIdleTime,
		DBConnectTimeout:      dbConnectTimeout,
		DBHealthTimeout:       dbHealthTimeout,
		HTTPReadHeaderTimeout: readHeaderTimeout,
		HTTPReadTimeout:       readTimeout,
		HTTPWriteTimeout:      writeTimeout,
		HTTPIdleTimeout:       idleTimeout,
		HTTPShutdownTimeout:   shutdownTimeout,
		AllowedOrigins:        parseCSV(get("ALLOWED_ORIGINS")),
		OTPHMACSecret:         get("OTP_HMAC_SECRET"),
		OTPLength:             otpLength,
		OTPExpiry:             otpExpiry,
		OTPResendCooldown:     otpCooldown,
		OTPMaxAttempts:        otpMaxAttempts,
		OTPRateLimitEmailHour: otpRateEmail,
		OTPRateLimitIPHour:    otpRateIP,
		EmailProvider:         emailProvider,
		EmailSendTimeout:      emailSendTimeout,
		SMTPHost:              get("SMTP_HOST"),
		SMTPPort:              smtpPort,
		SMTPTLSMode:           smtpTLSMode,
		SMTPUser:              get("SMTP_USER"),
		SMTPPass:              get("SMTP_PASS"),
		SMTPFrom:              get("SMTP_FROM"),
		JWTSigningSecret:      get("JWT_SIGNING_SECRET"),
		AccessTokenTTL:        accessTokenTTL,
		RefreshTokenTTL:       refreshTokenTTL,
		RefreshIdleTTL:        refreshIdleTTL,
	}

	if err := cfg.Validate(); err != nil {
		errs = append(errs, err)
	}

	if len(errs) > 0 {
		return Config{}, errors.Join(errs...)
	}

	return cfg, nil
}

// Validate checks configuration invariants without exposing secret values in error text.
func (c Config) Validate() error {
	var errs []error

	switch c.AppEnv {
	case EnvDevelopment, EnvTest, EnvStaging, EnvProduction:
	default:
		errs = append(errs, fmt.Errorf("invalid APP_ENV %q: must be one of development, test, staging, production", c.AppEnv))
	}

	switch c.GinMode {
	case "debug", "test", "release":
	default:
		errs = append(errs, fmt.Errorf("invalid GIN_MODE %q: must be one of debug, test, release", c.GinMode))
	}

	switch c.LogLevel {
	case "debug", "info", "warn", "error":
	default:
		errs = append(errs, fmt.Errorf("invalid LOG_LEVEL %q: must be one of debug, info, warn, error", c.LogLevel))
	}

	if c.Port < 1 || c.Port > 65535 {
		errs = append(errs, fmt.Errorf("invalid PORT %d: must be between 1 and 65535", c.Port))
	}

	if c.DatabaseURL == "" {
		errs = append(errs, errors.New("DATABASE_URL is required"))
	} else if err := validateDatabaseURL(c.DatabaseURL); err != nil {
		errs = append(errs, err)
	}

	if c.DBMaxConns < 1 || c.DBMaxConns > 200 {
		errs = append(errs, errors.New("DB_MAX_CONNS must be between 1 and 200"))
	}
	if c.DBMinConns < 0 {
		errs = append(errs, errors.New("DB_MIN_CONNS must be non-negative"))
	}
	if c.DBMinConns > c.DBMaxConns {
		errs = append(errs, errors.New("DB_MIN_CONNS cannot exceed DB_MAX_CONNS"))
	}

	if c.DBMaxConnLifetime <= 0 {
		errs = append(errs, errors.New("DB_MAX_CONN_LIFETIME must be positive"))
	}
	if c.DBMaxConnIdleTime <= 0 {
		errs = append(errs, errors.New("DB_MAX_CONN_IDLE_TIME must be positive"))
	}
	if c.DBConnectTimeout <= 0 {
		errs = append(errs, errors.New("DB_CONNECT_TIMEOUT must be positive"))
	}
	if c.DBHealthTimeout <= 0 {
		errs = append(errs, errors.New("DB_HEALTH_TIMEOUT must be positive"))
	}

	if c.HTTPReadHeaderTimeout <= 0 {
		errs = append(errs, errors.New("HTTP_READ_HEADER_TIMEOUT must be positive"))
	}
	if c.HTTPReadTimeout <= 0 {
		errs = append(errs, errors.New("HTTP_READ_TIMEOUT must be positive"))
	}
	if c.HTTPWriteTimeout <= 0 {
		errs = append(errs, errors.New("HTTP_WRITE_TIMEOUT must be positive"))
	}
	if c.HTTPIdleTimeout <= 0 {
		errs = append(errs, errors.New("HTTP_IDLE_TIMEOUT must be positive"))
	}
	if c.HTTPShutdownTimeout <= 0 {
		errs = append(errs, errors.New("HTTP_SHUTDOWN_TIMEOUT must be positive"))
	}

	for _, origin := range c.AllowedOrigins {
		u, err := url.Parse(origin)
		if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Host == "" {
			errs = append(errs, fmt.Errorf("invalid origin in ALLOWED_ORIGINS: %q", origin))
		}
		if c.AppEnv == EnvProduction && origin == "*" {
			errs = append(errs, errors.New("wildcard ALLOWED_ORIGINS is not allowed in production"))
		}
	}

	if c.AppEnv == EnvProduction || c.AppEnv == EnvStaging {
		if len(c.OTPHMACSecret) < 32 {
			errs = append(errs, errors.New("OTP_HMAC_SECRET must be at least 32 bytes in staging/production"))
		}
		if c.EmailProvider == "" || c.EmailProvider == "fake" {
			errs = append(errs, errors.New("EMAIL_PROVIDER cannot be empty or fake in staging/production"))
		}
		if len(c.JWTSigningSecret) < 32 {
			errs = append(errs, errors.New("JWT_SIGNING_SECRET must be at least 32 bytes in staging/production"))
		}
	} else {
		if c.OTPHMACSecret != "" && len(c.OTPHMACSecret) < 32 {
			errs = append(errs, errors.New("OTP_HMAC_SECRET must be at least 32 bytes when configured"))
		}
		if c.JWTSigningSecret != "" && len(c.JWTSigningSecret) < 32 {
			errs = append(errs, errors.New("JWT_SIGNING_SECRET must be at least 32 bytes when configured"))
		}
	}
	if c.AccessTokenTTL <= 0 {
		errs = append(errs, errors.New("ACCESS_TOKEN_TTL must be positive"))
	}
	if c.RefreshTokenTTL <= 0 {
		errs = append(errs, errors.New("REFRESH_TOKEN_TTL must be positive"))
	}
	if c.RefreshIdleTTL <= 0 {
		errs = append(errs, errors.New("REFRESH_IDLE_TTL must be positive"))
	}
	if c.RefreshIdleTTL > c.RefreshTokenTTL {
		errs = append(errs, errors.New("REFRESH_IDLE_TTL cannot exceed REFRESH_TOKEN_TTL"))
	}
	if c.OTPHMACSecret != "" && c.JWTSigningSecret != "" && c.OTPHMACSecret == c.JWTSigningSecret {
		errs = append(errs, errors.New("JWT_SIGNING_SECRET must be distinct from OTP_HMAC_SECRET"))
	}
	if c.OTPLength < 6 || c.OTPLength > 10 {
		errs = append(errs, errors.New("OTP_LENGTH must be between 6 and 10"))
	}
	if c.OTPExpiry <= 0 {
		errs = append(errs, errors.New("OTP_EXPIRY must be positive"))
	}
	if c.OTPResendCooldown <= 0 {
		errs = append(errs, errors.New("OTP_RESEND_COOLDOWN must be positive"))
	}
	if c.OTPMaxAttempts < 1 || c.OTPMaxAttempts > 20 {
		errs = append(errs, errors.New("OTP_MAX_ATTEMPTS must be between 1 and 20"))
	}
	if c.OTPRateLimitEmailHour < 1 {
		errs = append(errs, errors.New("OTP_RATE_LIMIT_PER_EMAIL_HOUR must be at least 1"))
	}
	if c.OTPRateLimitIPHour < 1 {
		errs = append(errs, errors.New("OTP_RATE_LIMIT_PER_IP_HOUR must be at least 1"))
	}
	if c.EmailSendTimeout <= 0 {
		errs = append(errs, errors.New("EMAIL_SEND_TIMEOUT must be positive"))
	}
	if c.EmailProvider == "smtp" {
		if strings.TrimSpace(c.SMTPHost) == "" {
			errs = append(errs, errors.New("SMTP_HOST is required when EMAIL_PROVIDER=smtp"))
		}
		if c.SMTPPort < 1 || c.SMTPPort > 65535 {
			errs = append(errs, errors.New("SMTP_PORT must be between 1 and 65535"))
		}
		if c.SMTPTLSMode != "starttls" && c.SMTPTLSMode != "tls" {
			errs = append(errs, errors.New("SMTP_TLS_MODE must be starttls or tls (plaintext is not allowed)"))
		}
		if strings.TrimSpace(c.SMTPUser) == "" {
			errs = append(errs, errors.New("SMTP_USER is required when EMAIL_PROVIDER=smtp"))
		}
		if c.SMTPPass == "" {
			errs = append(errs, errors.New("SMTP_PASS is required when EMAIL_PROVIDER=smtp"))
		}
		if strings.TrimSpace(c.SMTPFrom) == "" {
			errs = append(errs, errors.New("SMTP_FROM is required when EMAIL_PROVIDER=smtp"))
		}
	}

	return errors.Join(errs...)
}

// Address returns the listen address for the HTTP server.
func (c Config) Address() string {
	return fmt.Sprintf(":%d", c.Port)
}

// RedactedDBHost returns only the database host and name for safe diagnostic logging.
func (c Config) RedactedDBHost() string {
	u, err := url.Parse(c.DatabaseURL)
	if err != nil {
		return "unknown"
	}
	return fmt.Sprintf("%s%s", u.Host, u.Path)
}

func validateDatabaseURL(raw string) error {
	u, err := url.Parse(raw)
	if err != nil {
		// Do not include err or raw URL, as url.Parse errors can echo credentials.
		return errors.New("DATABASE_URL is not a valid URL")
	}
	if u.Scheme != "postgres" && u.Scheme != "postgresql" {
		return errors.New("DATABASE_URL must use postgres:// or postgresql:// scheme")
	}
	if u.Host == "" {
		return errors.New("DATABASE_URL must include a host")
	}
	if strings.TrimPrefix(u.Path, "/") == "" {
		return errors.New("DATABASE_URL must include a database name")
	}
	return nil
}

func parseIntDefault(raw string, def int, key string) (int, error) {
	if raw == "" {
		return def, nil
	}
	v, err := strconv.Atoi(raw)
	if err != nil {
		return 0, fmt.Errorf("invalid integer for %s", key)
	}
	return v, nil
}

func parseDurationDefault(raw string, def time.Duration, key string) (time.Duration, error) {
	if raw == "" {
		return def, nil
	}
	d, err := time.ParseDuration(raw)
	if err != nil {
		return 0, fmt.Errorf("invalid duration for %s", key)
	}
	return d, nil
}

func parseCSV(raw string) []string {
	if raw == "" {
		return nil
	}
	parts := strings.Split(raw, ",")
	out := make([]string, 0, len(parts))
	for _, p := range parts {
		if trimmed := strings.TrimSpace(p); trimmed != "" {
			out = append(out, trimmed)
		}
	}
	return out
}
