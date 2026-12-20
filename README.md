<p align="center">
  <img src="Branding/valufi-readme-banner.png" alt="ValuFi — Value Your Money" width="100%">
</p>

<h1 align="center">ValuFi — Personal Finance, Reimagined</h1>

<p align="center">
  <strong>Your money. Your records. Your control.</strong><br>
  A privacy-first, offline-first personal finance platform built with Flutter, Go and PostgreSQL.
</p>

<p align="center">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-Mobile-00835F?style=for-the-badge&logo=flutter&logoColor=white">
  <img alt="Go" src="https://img.shields.io/badge/Go-API-00835F?style=for-the-badge&logo=go&logoColor=white">
  <img alt="PostgreSQL" src="https://img.shields.io/badge/PostgreSQL-Database-12392F?style=for-the-badge&logo=postgresql&logoColor=white">
  <img alt="Development status" src="https://img.shields.io/badge/Status-Early%20Development-0B3027?style=for-the-badge">
</p>

<p align="center">
  <a href="#the-vision">Vision</a> •
  <a href="#feature-roadmap">Features</a> •
  <a href="#architecture">Architecture</a> •
  <a href="#getting-started">Getting Started</a> •
  <a href="#contributing">Contribute</a>
</p>

> **Early development:** This repository is being built in public. The project documentation, branding, Go module, initial dependencies and local development database setup are the current foundation. The mobile app, API functionality, encryption, reporting, backups and AI features are planned, not yet released or independently security-audited.

## The vision

**ValuFi** combines **Value + Finance**. It is designed for people who want to understand their money without handing their entire financial history to a centralized service.

Record what you earn, track what you spend, set meaningful goals, manage cash and accounts, and understand your financial progress from one premium mobile experience.

### Design principles

| 🔒 Privacy first | 📱 Offline first | 📊 Clarity first |
| :--- | :--- | :--- |
| Design private financial records to remain encrypted on the user's device. | Plan for a responsive core experience without an internet connection after enrollment. | Use an accurate local ledger and understandable financial visualizations. |

| 🎯 Goal driven | 🎨 Premium by design | 🛠️ Built in public |
| :--- | :--- | :--- |
| Make targets, savings and outstanding payments visible. | Create a consistent emerald/mint design system with accessible, purposeful motion. | Share architecture, decisions, milestones and progress transparently. |

## Feature roadmap

All features below are planned unless the implementation status explicitly says otherwise.

| Core experience | Planned functionality |
| --- | --- |
| 💰 Income and expenses | Quick entry, categories, tags, remarks, attachments and recurring transactions |
| 🏦 Financial accounts | Bank records, cash wallets, transfers, credit card tracking and masked details |
| 🎯 Financial goals | Monthly earning targets, savings goals, budgets and progress tracking |
| 📈 Insights | Period comparisons, income sources, spending breakdowns and savings trends |
| 🤝 Client payments | Clients, projects, receivables, partial payments and due reminders |
| 📄 Reports | Daily, weekly, monthly, yearly and custom PDF/CSV statements |
| 🔐 Private vault | App PIN, optional biometrics, encryption and carefully scoped sensitive reveals |
| ☁️ Backup and restore | Encrypted snapshots in the user's own Google Drive and portable recovery |
| 👥 Community | Minimal signup, user profiles, optional referral codes and a separate admin portal |
| ✨ Future intelligence | On-device OCR, voice-to-draft entry, explainable insights and an optional AI assistant |

## Architecture

ValuFi aims to separate account services from sensitive financial records. The backend is a proposed modular monolith; actual implementation and security validation are upcoming.

```mermaid
flowchart LR
    subgraph D["User device"]
        A["Flutter mobile app"]
        B["Encrypted SQLite ledger"]
        C["Encrypted receipts"]
        E["Local reports & backup"]
        A --> B
        A --> C
        B --> E
        C --> E
    end
    A <-->|"Identity, referrals, settings"| G["Go / Gin API"]
    G --> P[("PostgreSQL")]
    W["Next.js admin"] --> G
    E -->|"Encrypted snapshot"| H["User's Google Drive"]
    E -->|"Explicit user export"| X["PDF / CSV / share"]
```

**Privacy boundary:** planned server APIs handle identity, signup, referrals, device sessions, configuration and support. The private journal and receipts are intended to remain in locally encrypted storage. Any report sent through an optional email service requires explicit user action and separate processing safeguards. Cloud AI is optional and would receive only user-approved minimized data.

ValuFi is a record-management application, not a bank, payment network, investment advisor or money custody service. Bank balance records are user-maintained; no live bank integrations are claimed.

## Tech stack

| Layer | Selected technology |
| --- | --- |
| Mobile | Flutter · Dart · Riverpod |
| API | Go · Gin |
| Server database | PostgreSQL · pgx · sqlc · Goose |
| Local financial storage | Drift · SQLCipher (planned, integration to verify) |
| Admin web | Next.js · TypeScript · Tailwind CSS |
| Design and motion | Manrope · Flutter animations · optional Rive/Lottie |
| Export and backup | Local PDF/CSV generation · Google Drive API |
| Infrastructure | Docker Compose · Nginx · Hostinger VPS |
| Future AI | Local deterministic financial tools · optional opt-in AI gateway |

## Project structure

```text
ValuFi/
├── Branding/        # Brand assets
├── docs/            # Product, architecture, UI and roadmap
├── server/          # Go module and backend development
│   ├── go.mod
│   ├── go.sum
│   └── .env.example
├── mobile/          # Planned Flutter app
├── admin-web/       # Planned admin portal
├── infra/           # Planned deployment configuration
└── README.md
```

The exact directory structure evolves by phase. The current Go module is named `valufi/server`; references to a backend directory in earlier specifications should use `server/`.

## Documentation

Start with the roadmap, then read the sections needed for your task:

| Document | Purpose |
| --- | --- |
| [Product requirements](docs/01_PRODUCT_REQUIREMENTS.md) | Vision, features, finance calculations and business rules |
| [Architecture & security](docs/02_ARCHITECTURE_SECURITY.md) | Storage boundaries, database design, APIs and security |
| [Mobile UI/UX](docs/03_MOBILE_UI_UX.md) | Screen inventory, design system and motion |
| [Roadmap & agent playbook](docs/04_ROADMAP_AGENT_PLAYBOOK.md) | Phases, task context, acceptance criteria and verification |

## Development roadmap

| Phase | Milestone | Status |
| :--- | :--- | :--- |
| P0 | Foundation, project setup, branding and secure-storage spikes | 🚧 In progress |
| P1 | Authentication, profiles, security and referrals | Planned |
| P2 | Accounts, cash, transactions and local ledger | Planned |
| P3 | Targets, budgeting, dashboards and insights | Planned |
| P4 | Statements, invoices and exports | Planned |
| P5 | Encrypted backup and recovery | Planned |
| P6 | Advanced finance and admin tools | Planned |
| P7 | AI-powered assistance and automation | Future |
| P8 | Security review, deployment and public beta | Planned |

## Getting started

### Requirements for the current foundation

- Go installed (verify using `go version`).
- PostgreSQL installed and running locally.
- Git and a code editor such as VS Code or Antigravity.

Flutter and Node.js will be needed when their respective application modules are introduced.

### Initialize a local development environment

From your local clone's root, run:

```bash
cd server
go mod download
```

Create a dedicated local development database and copy `server/.env.example` to `server/.env`. Configure a local database role, password and connection URL yourself. URL-encode reserved characters in the password, keep the file private and never commit your live credentials.

> On `main` (`73415d1`): Go API foundation, Goose baseline, `sqlc` (`pgx/v5`), `server-ci.yml`, `govulncheck` clean; Flutter `mobile/` Brand Kit foundation (PR #1) and upstream **SQLCipher `4.18.0 community`** encrypted local storage + Android Keystore two-process restart verification (PR #2; iOS pending macOS/Xcode). On branch `feat/p0-domain-admin-foundation`: **P0.05** pure Dart finance domain engine (`20/20` tests) and **P0.06** Next.js `admin-web/` foundation (`0` npm vulns) and `.github/workflows/admin-ci.yml`. Authentication, live financial tables, and production deployment are not yet implemented.

### Native local development (no Docker required)

- **Go API & PostgreSQL (`server/`):** ensure local PostgreSQL (`valufi_dev`) is running, copy `server/.env.example` → `server/.env`, then:
  ```powershell
  cd server
  .\scripts\db.ps1 validate
  .\scripts\db.ps1 status
  go run ./cmd/api
  ```
- **Flutter mobile (`mobile/`):**
  ```powershell
  cd mobile
  flutter pub get
  flutter analyze
  flutter test
  ```
- **Admin web (`admin-web/`):**
  ```powershell
  cd admin-web
  npm ci
  npm run dev
  ```

All three GitHub Actions workflows (`server-ci.yml`, `mobile-ci.yml`, `admin-ci.yml`) remain active independently; `server-ci.yml` runs against a disposable PostgreSQL CI service container. Never point automated tests or destructive migration commands at production databases.

### Pinned server CLI tools

Install the pinned versions used by CI:

```bash
go install github.com/pressly/goose/v3/cmd/goose@v3.30.2
go install github.com/sqlc-dev/sqlc/cmd/sqlc@v1.31.1
go install golang.org/x/vuln/cmd/govulncheck@v1.11.0
```

Common server commands (from `server/`):

```powershell
.\scripts\db.ps1 validate
.\scripts\db.ps1 status
.\scripts\db.ps1 up
.\scripts\db.ps1 down-to-zero   # disposable/dev databases only
.\scripts\db.ps1 roundtrip      # validate -> up -> status -> down-to 0 -> up
.\scripts\db.ps1 sqlc           # regenerate db/generated from db/migrations + db/queries
```

On POSIX/Linux/macOS, use `./scripts/db.sh` with the same actions (`DATABASE_URL` required for DB actions). Never point destructive migration commands or integration tests (`TEST_DATABASE_URL`) at production databases.

## Security and privacy

- The intended model is local-first with an encrypted journal and encrypted attachments.
- The app will not store card CVV/CVC, full card numbers, ATM or UPI PINs, banking passwords or OTPs.
- The backend will not have a general endpoint for uploading private financial history.
- Local backups and report exports are separate from account-service data.
- Security controls are engineering goals until implemented, tested and reviewed. Do not use this early repository to store real financial records.

Please do not post financial records, credentials, tokens, private account data or vulnerability details in public issues.

## Contributing

ValuFi is being developed in public. Thoughtful feedback, architecture suggestions, accessibility reviews, test ideas and small well-scoped contributions are welcome.

1. Review the roadmap and the relevant feature requirements.
2. Open an issue to discuss significant changes before implementation.
3. Keep a pull request focused on a single feature or fix.
4. Respect the local-first privacy boundary and finance calculation rules.
5. Include tests and explain what has actually been verified.

A formal open-source license and contribution/security policies will be added as the project matures. Until a license is selected and published, do not assume permission to redistribute or reuse the source or brand assets.

## Maintainer

**Toshak Sharma** — Software Engineer  

<p align="center">
  If you believe personal finance should be private, transparent and beautifully designed,<br>
  follow the project's progress and consider giving the repository a ⭐.
</p>

<p align="center"><strong>Value Your Money.</strong></p>
