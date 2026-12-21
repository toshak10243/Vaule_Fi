package main

import (
	"context"
	"encoding/hex"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"github.com/gin-gonic/gin"

	"valufi/server/internal/adminauth"
	"valufi/server/internal/auth"
	"valufi/server/internal/config"
	"valufi/server/internal/email"
	"valufi/server/internal/middleware"
	"valufi/server/internal/otp"
	"valufi/server/internal/platform/database"
	"valufi/server/internal/platform/logging"
	"valufi/server/internal/profiles"
	"valufi/server/internal/server"
	"valufi/server/internal/sessions"
	"valufi/server/internal/users"
	"valufi/server/internal/webauthn"
)

func main() {
	if err := run(); err != nil {
		fmt.Fprintf(os.Stderr, "valufi api startup failed: %v\n", err)
		os.Exit(1)
	}
}

func run() error {
	cfg, err := config.Load()
	if err != nil {
		return fmt.Errorf("configuration error: %w", err)
	}

	logger := logging.New(cfg.AppEnv, cfg.LogLevel)
	slog.SetDefault(logger)

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	pool, err := database.NewPool(ctx, cfg)
	if err != nil {
		logger.Error("database_connect_failed", slog.String("db_target", cfg.RedactedDBHost()))
		return err
	}
	defer pool.Close()

	logger.Info("database_connected",
		slog.String("db_target", cfg.RedactedDBHost()),
		slog.Int("max_conns", int(cfg.DBMaxConns)),
		slog.Int("min_conns", int(cfg.DBMinConns)),
	)

	var authHandler *auth.Handler
	var signupSvc *auth.SignupService
	if cfg.OTPHMACSecret != "" {
		otpGen, err := otp.NewGenerator([]byte(cfg.OTPHMACSecret), cfg.OTPLength)
		if err != nil {
			return fmt.Errorf("otp configuration error: %w", err)
		}

		var sender email.Sender
		switch cfg.EmailProvider {
		case "fake":
			// Strictly rejected in staging/production by config.Validate().
			sender = email.NewFakeSender()
		case "smtp":
			smtpSender, err := email.NewSMTPSender(email.SMTPConfig{
				Host:    cfg.SMTPHost,
				Port:    cfg.SMTPPort,
				TLSMode: cfg.SMTPTLSMode,
				User:    cfg.SMTPUser,
				Pass:    cfg.SMTPPass,
				From:    cfg.SMTPFrom,
				Timeout: cfg.EmailSendTimeout,
			})
			if err != nil {
				return fmt.Errorf("smtp configuration error: %w", err)
			}
			sender = smtpSender
		default:
			return fmt.Errorf("unsupported EMAIL_PROVIDER %q", cfg.EmailProvider)
		}

		usersRepo := users.NewPostgresRepository(pool)
		usersSvc := users.NewRegistrationService(usersRepo, nil, nil)
		authStore := auth.NewPostgresStore(pool)
		signupSvc = auth.NewSignupService(
			usersSvc,
			authStore,
			otpGen,
			sender,
			auth.Policy{
				Expiry:                  cfg.OTPExpiry,
				ResendCooldown:          cfg.OTPResendCooldown,
				MaxAttempts:             cfg.OTPMaxAttempts,
				MaxChallengesPerEmailHr: cfg.OTPRateLimitEmailHour,
				MaxChallengesPerIPHr:    cfg.OTPRateLimitIPHour,
				EmailSendTimeout:        cfg.EmailSendTimeout,
			},
			nil,
			nil,
		)
		authHandler = auth.NewHandler(signupSvc)
	}

	var sessionHandler *sessions.Handler
	var webauthnHandler *webauthn.Handler
	var profileHandler *profiles.Handler
	var authMW gin.HandlerFunc
	if cfg.JWTSigningSecret != "" {
		tokenMgr, err := sessions.NewTokenManager(
			[]byte(cfg.JWTSigningSecret),
			sessions.DefaultIssuer,
			sessions.DefaultAudience,
			cfg.AccessTokenTTL,
			nil,
		)
		if err != nil {
			return fmt.Errorf("jwt configuration error: %w", err)
		}
		sessionStore := sessions.NewPostgresStore(pool)
		sessionSvc := sessions.NewService(
			sessionStore,
			tokenMgr,
			sessions.Policy{
				RefreshTTL: cfg.RefreshTokenTTL,
				IdleTTL:    cfg.RefreshIdleTTL,
			},
			nil,
			nil,
		)
		sessionHandler = sessions.NewHandler(sessionSvc)
		profileRepo := profiles.NewPostgresRepository(pool)
		profileSvc := profiles.NewService(profileRepo, nil, nil)
		profileHandler = profiles.NewHandler(profileSvc)
		authMW = middleware.RequireAuth(sessionSvc)

		if rpID := strings.TrimSpace(os.Getenv("AUTH_RP_ID")); rpID != "" {
			originsRaw := strings.TrimSpace(os.Getenv("AUTH_ALLOWED_ORIGINS"))
			var origins []string
			for _, o := range strings.Split(originsRaw, ",") {
				if trimmed := strings.TrimSpace(o); trimmed != "" {
					origins = append(origins, trimmed)
				}
			}
			waCfg := webauthn.Config{
				RPDisplayName: "ValuFi",
				RPID:          rpID,
				RPOrigins:     origins,
			}
			waEngine, err := webauthn.NewEngine(waCfg)
			if err != nil {
				return fmt.Errorf("webauthn configuration error: %w", err)
			}
			waStore := webauthn.NewPostgresStore(pool)
			if signupSvc != nil {
				signupSvc.SetEnrollmentIssuer(func(ctx context.Context, tx auth.Tx, userID string, now time.Time) (string, error) {
					rawTok, digestHex, err := webauthn.GenerateEnrollmentToken()
					if err != nil {
						return "", err
					}
					if err := tx.SaveEnrollmentAuthorization(ctx, userID, "initial_passkey_enrollment", digestHex, now.Add(webauthn.DefaultEnrollmentAuthTTL)); err != nil {
						return "", err
					}
					return rawTok, nil
				})
			}
			waSvc := webauthn.NewService(waEngine, waStore, sessionSvc, waCfg, nil)
			webauthnHandler = webauthn.NewHandler(waSvc)
		}
	}

	var adminHandler *adminauth.Handler
	if rawKey := os.Getenv("ADMIN_TOTP_ENC_KEY_HEX"); rawKey != "" {
		encKey, err := hex.DecodeString(rawKey)
		if err != nil || len(encKey) != adminauth.TOTPKeyBytes {
			return errors.New("ADMIN_TOTP_ENC_KEY_HEX must be 64 hex characters (32 bytes)")
		}
		adminSvc := adminauth.NewService(pool, adminauth.DefaultSessionTTL, nil)
		adminHandler = adminauth.NewHandler(adminSvc, encKey)
	}

	router := server.NewRouterWithAll(cfg, logger, pool, authHandler, sessionHandler, profileHandler, webauthnHandler, adminHandler, authMW)

	httpServer := &http.Server{
		Addr:              cfg.Address(),
		Handler:           router,
		ReadHeaderTimeout: cfg.HTTPReadHeaderTimeout,
		ReadTimeout:       cfg.HTTPReadTimeout,
		WriteTimeout:      cfg.HTTPWriteTimeout,
		IdleTimeout:       cfg.HTTPIdleTimeout,
	}

	errCh := make(chan error, 1)
	go func() {
		logger.Info("server_starting",
			slog.String("app", cfg.AppName),
			slog.String("env", cfg.AppEnv),
			slog.String("addr", cfg.Address()),
		)
		if err := httpServer.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errCh <- err
		}
		close(errCh)
	}()

	select {
	case err := <-errCh:
		if err != nil {
			return fmt.Errorf("http server error: %w", err)
		}
	case <-ctx.Done():
		logger.Info("server_shutdown_started", slog.Duration("timeout", cfg.HTTPShutdownTimeout))
		shutdownCtx, cancel := context.WithTimeout(context.Background(), cfg.HTTPShutdownTimeout)
		defer cancel()
		if err := httpServer.Shutdown(shutdownCtx); err != nil {
			return fmt.Errorf("graceful shutdown failed: %w", err)
		}
		logger.Info("server_shutdown_complete")
	}

	return nil
}
