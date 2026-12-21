package main

import (
	"bufio"
	"context"
	"fmt"
	"os"
	"strings"
	"time"

	"golang.org/x/term"

	"valufi/server/internal/adminauth"
	"valufi/server/internal/config"
	"valufi/server/internal/platform/database"
)

func main() {
	if err := run(); err != nil {
		fmt.Fprintf(os.Stderr, "seed-admin failed: %v\n", err)
		os.Exit(1)
	}
}

func run() error {
	cfg, err := config.Load()
	if err != nil {
		return fmt.Errorf("configuration error: %w", err)
	}

	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	pool, err := database.NewPool(ctx, cfg)
	if err != nil {
		return fmt.Errorf("database connection failed: %w", err)
	}
	defer pool.Close()

	// Refuse repeated bootstrap so this CLI cannot bypass super_admin RBAC later.
	var existing int
	if err := pool.QueryRow(ctx, `SELECT COUNT(*) FROM admin_users WHERE role = 'super_admin'`).Scan(&existing); err != nil {
		return fmt.Errorf("check existing super_admin: %w", err)
	}
	if existing > 0 {
		return fmt.Errorf("bootstrap refused: a super_admin account already exists")
	}

	reader := bufio.NewReader(os.Stdin)
	fmt.Fprint(os.Stderr, "Initial super_admin email: ")
	email, err := reader.ReadString('\n')
	if err != nil {
		return err
	}
	email = strings.TrimSpace(email)

	fmt.Fprint(os.Stderr, "Display name: ")
	displayName, err := reader.ReadString('\n')
	if err != nil {
		return err
	}
	displayName = strings.TrimSpace(displayName)

	// Hidden password input — never accepted as a CLI flag or echoed to terminal.
	fmt.Fprint(os.Stderr, "Password (min 12 chars, hidden): ")
	pwBytes, err := term.ReadPassword(int(os.Stdin.Fd()))
	fmt.Fprintln(os.Stderr)
	if err != nil {
		return fmt.Errorf("read password: %w", err)
	}
	password := string(pwBytes)

	svc := adminauth.NewService(pool, adminauth.DefaultSessionTTL, nil)
	created, err := svc.ProvisionAdmin(ctx, email, displayName, password, adminauth.RoleSuperAdmin)
	if err != nil {
		_ = svc.RecordAudit(ctx, "", "admin_bootstrap_super_admin", "failure", "cli")
		return err
	}
	_ = svc.RecordAudit(ctx, created.ID.String(), "admin_bootstrap_super_admin", "success", "cli")
	fmt.Printf("Initial super_admin provisioned: id=%s email=%s\n", created.ID.String(), created.Email)
	return nil
}
