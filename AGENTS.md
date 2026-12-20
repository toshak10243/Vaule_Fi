# ValuFi — Agent & Engineering Standards

Read `docs/04_ROADMAP_AGENT_PLAYBOOK.md` sections **R-01**, **R-02**, **R-05**, and current phase **R-06** first.
Load only the relevant sections of the other three docs for the assigned task — do not load all specs unnecessarily.

## Documentation Lookup Map

| Doc | Owns |
| --- | --- |
| `docs/01_PRODUCT_REQUIREMENTS.md` | Scope, features (`F01`–`F12`), calculations (`P-05`), non-goals (`P-07`) |
| `docs/02_ARCHITECTURE_SECURITY.md` | Stack (`A-01`), storage boundary (`A-02`), layout (`A-03`), DB/API (`A-04`–`A-06`), security (`A-07`), backup/reports/AI (`A-08`–`A-09`), CI/CD & ops (`A-10`) |
| `docs/03_MOBILE_UI_UX.md` | Branding, tokens, routing, screen inventory (`S01`–`S58`), motion, accessibility |
| `docs/04_ROADMAP_AGENT_PLAYBOOK.md` | Phases (`R-03`), test matrix (`R-04`), agent contract (`R-05`), status board (`R-06`), decisions (`R-07`) |

## Core Boundaries & Non-Goals

- Go backend directory is `server/` (`module valufi/server`), **not** `backend/`.
- Local-first privacy boundary: financial records, balances, accounts, cards, receipts, goals, and backups remain **encrypted on-device** (Drift/SQLCipher). **No Supabase. No NestJS. No remote finance CRUD endpoints.**
- Server stores identity, referrals, devices, sessions, config, legal consents, support metadata, and admin governance only.
- ValuFi is a record-management app, not a bank, payment network, custody service, or financial advisor.
- Never store card PAN, CVV/CVC, ATM/UPI PINs, bank passwords, or OTPs.
- No floating-point money; use exact integer minor units (`paise`).

## Coding & Security Conventions

- **Secrets:** Never read, print, overwrite, log, or commit `.env`, credentials, private keys, OTPs, PINs, or private financial data. Use placeholder-only `.env.example`.
- **Logging:** Structured `slog` with allowlisted fields and automatic sensitive-key redaction. Never log query strings, cookies, auth headers, request bodies, or raw DB errors to clients.
- **Errors:** Use centralized API v1 envelopes (`internal/httpx`) with stable error codes and `meta.request_id`.
- **Dependencies:** Do not introduce unauthorized frameworks, unnecessary packages, or unplanned features. Keep lockfiles clean.
- **Phase discipline:** Implement only the currently assigned phase/task. Feature-gate incomplete modules. Ask before changing scope, security boundaries, money rules, or account recovery.

## Testing, Git & Delivery Rules

- Every task requires relevant automated verification before marking complete (`gofmt -l`, `go vet`, `go test`, `go build`; Flutter `dart format`/`analyze`/`test`; Next.js `lint`/`typecheck`/`test`/`build`).
- Automated CI tests must use **disposable test databases**, never production databases.
- Work on short-lived feature branches with PR review and required CI checks (see `docs/02_ARCHITECTURE_SECURITY.md` [A-10]).
- **Never** auto-commit, auto-push, configure live production deployment, or run production migrations without explicit owner approval.
- Record verified progress, command outputs, blockers, and next task in `docs/04_ROADMAP_AGENT_PLAYBOOK.md` [R-06].
