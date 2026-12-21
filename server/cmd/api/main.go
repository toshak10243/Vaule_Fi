package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"

	"valufi/server/internal/auth"
	"valufi/server/internal/config"
	"valufi/server/internal/email"
	"valufi/server/internal/otp"
	"valufi/server/internal/platform/database"
	"valufi/server/internal/platform/logging"
	"valufi/server/internal/server"
	"valufi/server/internal/users"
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
		signupSvc := auth.NewSignupService(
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

	router := server.NewRouterWithAuth(cfg, logger, pool, authHandler)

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
