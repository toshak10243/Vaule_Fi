# ValuFi — Technical Architecture, Data, API & Security

**Document ID:** VF-ARCH | **Revision:** 1.0 | **Status:** design baseline, not implemented or audited

> Read [PRD](01_PRODUCT_REQUIREMENTS.md) for product rules and feature IDs; [UI](03_MOBILE_UI_UX.md) for screen behavior; [Roadmap](04_ROADMAP_AGENT_PLAYBOOK.md) for delivery order. This file owns the data boundary, stack, schemas, API contracts, security and operational architecture. Any conflict affecting privacy/money must be resolved explicitly before coding.

## 1. Architectural decision record [A-01]

| Concern | Selected baseline |
|---|---|
| App | Flutter/Dart, Material foundation with custom design system; Android-first, iOS-compatible |
| State / routing | Riverpod, GoRouter (central auth/vault route guards) |
| HTTP / JSON | Dio, immutable typed DTOs (Freezed/json_serializable if useful); no finance API |
| Local DB | Drift (`2.36.0`) + `sqlite3` (`3.5.2`) with official upstream **SQLCipher (`4.18.0 community`)** via native build hook (`hooks: user_defines: sqlite3: source: sqlcipher`; BSD-style license; replaces EOL `sqlcipher_flutter_libs`). AES-256-CBC + HMAC-SHA512 verified on host and physical Android device `I2302`; fail-closed `PRAGMA cipher_version;` check; migrations in Drift |
| Keys and auth | OS Keystore/Keychain via `flutter_secure_storage` (`11.2.0`: Android `resetOnError: false`, iOS `first_unlock_this_device`), CSPRNG 256-bit random DEK stored separately as 64-hex-char raw key; Android cloud backup & D2D transfer excluded via `allowBackup="false"`, `fullBackupContent="false"`, and `data_extraction_rules.xml`; never plaintext secrets or DB fallback |
| Charts / motion | fl_chart or equivalent; Flutter built-in implicit animations/AnimationController; Rive/Lottie optional branded micro-interactions, license review, reduced motion |
| Files / reporting | File picker/camera, encrypted local app-private storage, dart pdf + printing, platform share/save APIs; CSV |
| Backups | Google OAuth + Drive API appDataFolder; encrypted versioned archive; optional user-selected encrypted file |
| Reminders | flutter_local_notifications, timezone; OS WorkManager/BGTaskScheduler only for eligible best-effort background work |
| Backend | Go + Gin REST API; modular monolith; Go standard library where useful |
| Server SQL | PostgreSQL, pgx/v5, sqlc typed SQL, Goose SQL migrations; no ORM required, no Supabase |
| Server auth | Email verification + strong account authentication (passkey recommended); short-lived access JWT, opaque rotating refresh sessions |
| Email | Transactional SMTP/HTTP provider abstraction (Resend or comparable); actual credentials server-side; asynchronous jobs |
| Queue / cache | PostgreSQL transactional outbox + small worker initially; Redis/Asynq optional only if load/operations justify it |
| Admin | Next.js + TypeScript + Tailwind, accessible components; separate admin BFF/session/security |
| Infra | Hostinger VPS, Ubuntu LTS, direct native service deployment (systemd / Nginx TLS reverse proxy; Docker/Compose not required), GitHub Actions, structured `slog`, health/metrics |
| Tests | Go testing/race/fuzz, PostgreSQL integration test container, Flutter unit/widget/integration, admin component/e2e |
| Future AI | On-device OCR/voice when practical; provider-neutral Go gateway only for explicitly approved cloud payloads |

Pin compatible current stable versions in lockfiles after a phase-0 compatibility spike; avoid guessed package versions. Prove encrypted database actually uses SQLCipher (engine/version and wrong-key tests), biometric-key behavior and restore on a physical device. If integration fails, pause; never silently use unencrypted SQLite. Go, Flutter and Next.js run in VS Code locally; Docker can host development PostgreSQL. Do not require Redis, Kubernetes or microservices for MVP.

## 2. System topology and trust boundaries [A-02]

```mermaid
flowchart LR
  subgraph Phone["Trusted user device (when unlocked)"]
    UI["Flutter UI + local domain services"] --> Ledger["Encrypted SQLite journal"]
    UI --> Files["Encrypted attachments"]
    UI --> Export["On-device report / backup"]
    Keys["Keystore / Keychain + PIN gate"] --> Ledger
    Keys --> Files
  end
  UI <-->|"HTTPS identity/session/config/support only"| API["Go Gin API"]
  Admin["Next.js Admin / BFF"] <-->|"role-scoped HTTPS"| API
  API --> PG["PostgreSQL identity & governance"]
  API --> Worker["Outbox / email worker"]
  Worker --> Mail["Email provider"]
  Export -->|"ciphertext only, OAuth"| Drive["User's Google Drive"]
  Export -->|"user explicitly exports"| Local["Download / share / mail composer"]
  Export -.->|"optional selected report, explicit consent"| Worker
  UI -.->|"future selective sanitized aggregate, opt-in"| AIG["Future AI gateway"]
```

No API / DB table for private transactions, amounts, balances, bank numbers, cards, receipts, goals or encrypted vault backups on ValuFi VPS. No admin "view ledger" or finance upload endpoint. A report-email endpoint is an explicit exception for user-selected report transmission, with temporary processing and provider disclosure, not persistent financial storage. Support uploads/user feedback can accidentally contain PII; warn, sanitize and enforce access/retention. A cloud backup is encrypted client-side and sent from phone directly to Drive. Access/refresh tokens and Google OAuth credentials never live in finance rows; no Drive tokens on ValuFi server unless a later separately consented design requires them. Do not store tokens/keys in SharedPreferences, analytics, screenshots or Git.

Cloud is not required for the enrolled user's daily journal. Network statuses are separate from local lock states: offline users cannot register or validate a new session/referral, but can operate an existing unlocked local vault. Backend revocation invalidates online service access; cannot claim to wipe an offline device. Logout/account switching closes DB, clears keys from memory and hides previous vault; explicit retention/removal choice.

## 3. Repository and code ownership [A-03]

```text
valufi/
├── docs/
│   ├── 01_PRODUCT_REQUIREMENTS.md
│   ├── 02_ARCHITECTURE_SECURITY.md
│   ├── 03_MOBILE_UI_UX.md
│   └── 04_ROADMAP_AGENT_PLAYBOOK.md
├── mobile/
│   ├── assets/branding/                 # ValuFi Brand Kit Flutter assets
│   ├── lib/
│   │   ├── app/                        # boot, routing, theme, localization
│   │   ├── core/                       # money, clock, crypto, errors, HTTP, DB, UI primitives
│   │   ├── features/
│   │   │   ├── auth/ profile/ settings/ referrals/
│   │   │   ├── dashboard/ accounts/ ledger/ transactions/ categories/
│   │   │   ├── targets/ budgets/ receivables/ clients/ projects/
│   │   │   ├── reports/ attachments/ backup/ notifications/
│   │   │   └── ...                      # phase-gated advanced modules
│   │   └── main.dart
│   ├── test/ integration_test/
│   ├── android/ ios/
│   └── pubspec.yaml
├── server/
│   ├── cmd/api/main.go                  # composition root; minimal main
│   ├── cmd/worker/main.go               # planned P1+ outbox worker
│   ├── internal/
│   │   ├── config/ platform/ httpx/ middleware/ server/
│   │   ├── health/
│   │   ├── auth/ users/ profile/ sessions/ devices/ referrals/
│   │   ├── email/ outbox/ notifications/ appconfig/
│   │   ├── legal/ privacy/ support/ admin/ audit/
│   │   └── ai/                         # later, feature gated
│   ├── db/migrations/ db/queries/ db/generated/
│   ├── api/openapi.yaml
│   ├── sqlc.yaml go.mod go.sum Dockerfile
│   ├── .env.example                     # placeholders only
│   └── tests/
├── admin-web/                          # app router, modules, contracts, tests
├── infra/                              # compose, nginx, deploy, backup, monitoring
├── scripts/                            # repeatable dev/bootstrap/check commands
├── .github/workflows/
├── .env.example                        # placeholders only
├── README.md
└── AGENTS.md                           # optional short pointer to docs, not a fifth master spec
```

Within a mobile feature: domain entities/use cases/interfaces; data repositories/Drift/API adapters; presentation screens/controllers/providers/widgets. UI must not call SQL or make independent financial calculations. Keep core Money/DateRange/Clock/Result/crypto abstractions shared. Flutter dependency direction presentation → domain ← data; use cases coordinate atomic repositories. Repository implementations by local vs remote responsibility, no redundant wrappers merely to satisfy architecture. Query projections/indexed SQL power dashboards; one shared calculation service for reports and UI.

Go feature modules: domain/service, repository interface/sqlc adapter, handler/DTO/routes and tests. Composition in cmd. Validate request boundaries; transaction management in service/repository, context deadlines, parameterized queries. No direct SQL built from client strings. Modules may call explicit service interfaces; avoid circular dependencies. OpenAPI contract checked in; generated code never hand-edited. Shared stable error format and request IDs. Backend never trusts mobile-provided admin roles/user IDs, amounts, referrer ownership or feature entitlements.

## 4. Cloud SQL model (PostgreSQL) [A-04]

Schema below is logical contract; add explicit migrations, enum/check constraints, FK indexes, UTC timestamps, unique indexes and versioned DTOs. UUID primary key unless stable natural/composite key specified. All mutable rows have created_at/updated_at; actor/user-specific access scoped server-side. Minimize personal fields. Use a separate schema/role or equivalent hard separation for admin permissions.

| Table | Key columns and constraints |
|---|---|
| users | id, email_normalized UNIQUE, email_verified_at, name, status(active/disabled/deletion_pending), last_login_at, deleted_at; normalize safely, do not strip plus tags or dots across providers |
| user_profiles | user_id PK/FK, display_name, avatar reference optional, profession, phone optional, phone_verified_at optional, dob optional only if justified; protected PII |
| user_preferences | user_id PK, locale, timezone, currency, report_period, notification choices; local-only preferences remain on phone |
| verification_challenges | id, subject/purpose, code_digest, salt/nonce, expires_at, attempts, resend_after, consumed_at; single use and short retention |
| passkey_credentials | id, user_id, credential_id UNIQUE, public_key, sign_count, transports, last_used_at, revoked_at; no private key |
| user_devices | id, user_id, opaque install_id unique per user, device label/platform, push token optional, enrolled_at, last_seen_at, revoked_at |
| refresh_sessions | id, user_id, device_id, token_digest UNIQUE, family_id, expires_at, rotated_at, revoked_at, replaced_by; no raw token |
| referral_codes | id, owner_id UNIQUE, code_normalized UNIQUE, status |
| referrals | id, referrer_user_id, referred_user_id UNIQUE, code_id, created_at, status; CHECK different users, no rewards initially |
| legal_versions | id, kind, version UNIQUE within kind, URL/content hash, effective_at |
| legal_consents | user_id, legal_version_id, accepted_at, source; unique pair |
| security_events | id, user_id optional, device/session id optional, event_type, outcome, request_id, occurred_at, restricted metadata (never OTP/token/finance/secret) |
| notification_preferences | user_id PK, channels/allowed types, quiet hours, updated_at |
| app_notifications | id, audience/user scope, template_type, status, published_at, expires_at; no sensitive data |
| email_outbox | id, recipient reference, template_type, encrypted ephemeral challenge payload or safe template vars, idempotency_key UNIQUE, scheduled_at, attempts, status, expires_at; delete secret payload after delivery/expiry |
| email_delivery_logs | id, job_id, provider_message_id, state, error_code, sent_at; no bodies/attachment/OTP |
| support_tickets | id, user_id, subject, type, state, consented sanitized diagnostics reference, owner/assignee, created_at |
| support_messages | id, ticket_id, author type/id, sanitized text, created_at; role-scoped |
| admin_identities | id, separate login identity, status, strong-auth metadata, created_at |
| roles / permissions / admin_role_bindings | role/permission identifiers; composite UNIQUE bindings; least privilege |
| admin_sessions | digest/session family, admin_id, expires/revoked, step_up_at |
| audit_logs | id, actor_type/id, action, target_type/id, request_id, outcome, timestamp, safe before/after summaries; append-only restricted |
| app_versions | platform, version, build_number, min_supported, notice, force_update policy; unique platform/build |
| feature_flags / app_config | key UNIQUE, typed value, rollout rules, version, updated_by; allowlist and audit changes |
| account_deletion_requests | id, user_id, state, requested_at, processed_at; bounded retention, explicit backup handling |
| idempotency_keys | principal_id, route_key, key, request_hash, result_ref, expires_at; unique scope; no stored financial payload |

Use CSPRNG code suffix collision retry within unique constraint (e.g. TOSH + 4 digits initially; allow 6+ if necessary, non-Latin/short names safe prefix fallback). Referral creation atomic with registration; prevent self/cycles where applicable and abuse; validation responses minimal, do not expose referrer emails. Do not count arbitrary code shares as joined. Race test simultaneous registrations.

OTP challenge: digest/HMAC with server-side secret, bounded number of guesses (6 digits has limited entropy), expiry proposed 5 min; cooldown proposed 60 s, max 5 tries per challenge + rate limit by destination, IP and device; generic responses to avoid enumeration. Challenge and account activation transactional; consumed/expired codes rejected. An asynchronous sender cannot send a hash: retain encrypted, short-lived send payload strictly in outbox until sent/expiry (redact logs, restricted access). No plaintext OTP in durable tables, analytics, or logs. Use provider test mode without production secret leakage.

## 5. Local SQL model and financial engine [A-05]

Per identity encrypted DB, local opaque UUID IDs, money INTEGER minor units, ISO 4217 currency, booleans/checks, effective_local_date + UTC occurred_at/audit timestamp, timezone identifier. Single base currency INR for core ledger; currency-aware schema now, FX feature off until specified. No REAL/float money. Parameterize SQL; foreign_keys enabled, migrations and transactional writes. Ensure bounds (signed 64-bit safe integer arithmetic) and reject invalid currency/overflow; use exact decimal parser at UI boundary. Ledger is source of truth.

| Local table | Essential columns / rules |
|---|---|
| vault_meta | vault_id, owner_identity_id, schema_version, backup format version, base_currency, created_at (no encryption key) |
| local_preferences | key, typed value; non-sensitive public styling can use SharedPreferences, sensitive settings encrypted |
| financial_accounts | id, name, kind(bank/cash/wallet/credit liability/loan/investment...), currency, ledger_account_id, archived_at, color/icon; account types not hardwired in UI |
| sensitive_account_details | account_id FK unique, optional encrypted account_number, last4, holder/branch/IFSC, notes; re-auth policy |
| cards | id, financial_account_id, card_kind, nickname, network, last4 only, issuer, optional expiry, limit_minor, billing/due rules, annual fee, reward points, archived_at |
| ledger_accounts | id, name, class(asset/liability/income/expense/equity), currency, source/linked entity, active, category_ref optional |
| journal_transactions | id, kind, occurred_at, effective_local_date, timezone, state(draft/posted/reversed), reference, payment_method, title, remarks, client_id/project_id nullable, source recurrence/import/payment refs, reversal_of_id/replacement_of_id, deleted_at, created/updated |
| ledger_entries | id, journal_id FK, ledger_account_id FK, signed_minor (debit +, credit −), currency; nonzero; require sum=0 per journal/currency before posting; prohibit mutation of posted entries |
| categories | id, kind(income/expense), parent_id optional, name, icon/color, ledger_account_id, archived_at, sort_order |
| payment_methods / tags | id, label, archived_at; journal_tags composite PK, custom_fields schema + typed local values in later phase |
| attachments | id, encrypted file relative id, media type, original display name sanitized, byte_size, checksum of appropriate integrity payload, key/version, created_at, deleted_at; journal_attachments/document links |
| clients / projects | local ids, name/contact optional, client_id, estimate/agreements, status, dates, remarks |
| receivables / payables | id, client/project/person reference, principal_minor, currency, due_date, description, lifecycle state, cancellation/credit adjustments |
| receivable_payments / payable_payments | id, item_id, posted_journal_id UNIQUE where appropriate, applied_minor, date; transactional link; prevent over-allocation |
| invoices / invoice_lines | id, local sequence unique by scope, client/project/receivable, issue/due dates, currency, line quantity/rate/tax/discount exact integer/decimal rules, status |
| financial_targets | id, scope, kind(earning/saving), amount_minor, currency, start/end local date, filter spec, state; unique default earning period per workspace/scope |
| budgets | id, category/scope, amount_minor, currency, period, rollover policy |
| savings_goals / savings_allocations | id, goal name/target/due, linked account optional, allocation amount/date/type and linked journal optional; allocation not independent asset |
| recurring_templates / occurrences | template id, schedule, next_due, auto-post/confirm, active; occurrence UNIQUE(template_id, intended_local_date), linked journal, state |
| reminders | id, entity type/id, local due+tz, OS schedule id, state, snooze, dedupe key |
| reconciliation_events | id, account_id, expected/actual minor units, correction journal id and reason |
| audit_local / trash_index | id, entity/operation, version, occurred_at, correction refs; no plaintext secrets; undo via valid reversals |
| import_batches / import_candidates | id, source fingerprint, status, dedupe decision, journal link; staged preview, idempotency |
| export_history | id, type, date/filter summary, status, explicit recipient reference optional; no plaintext exported bytes stored by default |
| backup_history | id, snapshot id, timestamp, encryption/format, byte count, receipt inclusion, status, Drive metadata; no recovery secret |
| loans / installment_schedules | loan/liability account, principal/rate exact decimal metadata, installments/principal/interest/due/paid refs (phase P6) |
| investments / assets / valuations | asset/quantity/date, cost/currency, manual valuation/rate/as_of, liability links (phase P6) |
| subscriptions / workspaces | cycle and next due linked recurring template; workspace scope and DB migration strategy (phase P6) |

Indexes: journal(effective_local_date,state), entries(journal_id), entries(account_id,journal_id), categories(parent_id), payables/receivables(due_date,state), transactions(client_id/project_id), recurring due, tags joins, attachment links. Search index/FST only within encryption boundary; no plaintext OS indexing. Derived balance caches/materialized summaries are optional and rebuildable; never authoritative. Use cursor pagination with (effective_date, occurred_at, id) stable order.

**Posting example** (all amounts paise; positive debit, negative credit):
- salary ₹10,000: bank +1000000, salary income -1000000.
- ATM ₹3,000: cash +300000, bank -300000. Fee ₹20: expense fee +2000, bank -2000 (separate or split).
- card purchase ₹1,000: expense +100000, credit-card liability -100000.
- card repayment: credit-card liability +100000, bank -100000.
- refund: bank/cash +amount, original category expense -amount, linked to original.
- loan disbursement: bank +principal, liability -principal; installment: liability +principal actually repaid, interest expense +interest, bank -(principal+interest).
- opening asset: bank +amount, equity -amount; liability opening: equity +amount, liability -amount; adjustment equity with explicit reason, not automatic income.
- Journal transaction and all lines plus payment/receipt links commit in one DB transaction. Require at least two nonzero lines, same currency, sum=0, valid active accounts, no overflow, correct normal classes. SQLite doesn't provide a simple cross-row CHECK; application posting gate + trigger/transaction test enforce invariants and reconciliation detects corruption. No partially posted entries.
- Correct posted entries by atomic reversing journal and replacement, related item status recomputed. Reports count posted signed activity including reversals (original may be marked reversed but must still be counted with reversal). Drafts excluded; soft deletion creates compensating entries. For corrections assign effective day according to explicit policy (default original effective date for correction; show history/impact; real refund uses actual refund date). Do not both omit original and include reversal.
- Use shared calculator implementing PRD P-05 for all dashboard/PDF queries. Period boundaries based on effective local date; intervals start inclusive/end exclusive; compare valid periods, avoid silent average/FX assumptions. Snapshot statements capture coherent read transaction.

## 6. API v1 contracts (Go) [A-06]

Base /api/v1; HTTPS, JSON UTF-8, Authorization Bearer access token (mobile), admin HttpOnly secure same-site session/cookie + CSRF protections via BFF. Public auth routes rate-limited. Every mutable user request validates owner from credential; no arbitrary user_id from body. Pagination cursor with limit max 100 initially. Query/filter allowlist. Generate OpenAPI schemas/required fields/enum/status; contract below is initial design, not live server.

Response success: `{"data": {...}, "meta": {"request_id": "..."} }`. Error: `{"error":{"code":"VALIDATION_ERROR","message":"Check the highlighted fields.","fields":{"email":"Invalid address"}}, "meta": {"request_id":"..."}}`. 400 validation, 401 invalid session, 403 insufficient permission, 404 owner-scoped not found, 409 conflict, 413 too large, 422 domain rule, 429 retry-after, 503 unavailable. No stack traces or field-sensitive echo. Use Idempotency-Key on account creation, referral and report requests; same key with mismatched request hash returns 409. HTTP statuses meaningful; avoid all-200 APIs.

| Method / path | Purpose / security |
|---|---|
| GET /health/live, /health/ready | non-sensitive liveness/readiness; readiness internal or limited |
| GET /app/config, /legal/current | public versioned config/consent metadata, cache; no secret settings |
| POST /auth/signup/start | name, email, referral_code?, consent versions; generic accepted + challenge_id; rate limit |
| POST /auth/email/resend | challenge_id; cooldown/expiry, generic response |
| POST /auth/email/verify | challenge_id, code; one-time limited enrollment token/sign-in continuation; not vault key |
| POST /auth/passkeys/register/options, /finish | authenticated enrollment challenge/response; verify origin/RP ID/device platform |
| POST /auth/signin/start | email; generic challenge/eligible sign-in, no account enumeration |
| POST /auth/passkeys/login/options, /finish | strong login, signed challenge verification; issue session |
| POST /auth/session/refresh | opaque token rotation, reuse detection and family revocation |
| POST /auth/logout | revoke active refresh family; explicit local lock/retention separately |
| GET /me, PATCH /me/profile | own user; validated allowed profile fields; verified email change separate flow |
| PATCH /me/preferences | own allowed server prefs; not financial settings |
| POST /me/email/change/start, /verify | fresh strong auth + old/new ownership checks and notices |
| GET /me/devices, DELETE /me/devices/:id | current user's device list; strong re-auth for revoke; owned scope |
| GET /me/sessions, DELETE /me/sessions/:id | own sessions; revoke all option via POST /me/sessions/revoke-all |
| GET /me/referrals | own code and evidence-based counts; no unrelated PII |
| POST /referrals/validate | normalized code, boolean/neutral validity; rate limit |
| GET /me/notifications, PATCH /me/notifications/:id | own announcements/read; no financial data |
| GET/PATCH /me/notification-preferences | own settings |
| POST /me/data-export | account-service metadata only; local finance export remains on phone |
| POST /me/deletion/request | recent strong re-auth; explain effects; confirm intent/idempotent |
| POST /support/tickets, GET /support/tickets | own tickets and safe feedback, bounded text |
| GET /support/tickets/:id, POST /support/tickets/:id/messages | owner-scoped |
| POST /reports/email | optional explicit report exception; verified own email by default, capped size, re-auth/consent, dedupe and transient processing; feature off until safeguards tested |
| GET /reports/email/:job_id | own delivery state/metadata only, no PDF returned |
| /admin/auth/* | separate passkey/MFA-auth, session + CSRF, rate limits |
| GET /admin/users, GET /admin/users/:id | RBAC paginated metadata only; redact PII for support |
| PATCH /admin/users/:id/status, POST /admin/users/:id/revoke-sessions | elevated role, reason, step-up, audit |
| GET /admin/referrals, /admin/metrics | registered/conversion/operational aggregates, no finance |
| GET/PATCH /admin/app-config, /admin/feature-flags, /admin/versions | owner/operator scoped, validation, change audit |
| GET/POST /admin/announcements; GET/PATCH /admin/support/tickets/:id | RBAC plus audit, text sanitization |
| GET /admin/audit, /admin/security-events, /admin/email-jobs | restricted metadata; never raw OTP/PDF/secrets |
| POST /ai/query (future) | explicitly consented minimized aggregate; feature flag, quota, prompt firewall; no generic vault access |

Endpoint methods for nested actions/options may be normalized in OpenAPI; update this document and contract together. No /transactions, /bank-accounts, /receipts, /ledger or /goals remote endpoints. Local repository methods supply these functions. Do not implement a hidden finance sync service.

## 7. Auth, crypto, privacy and threat model [A-07]

Design target: OWASP MASVS/ASVS-aligned controls, not "bank-level security" certification. Email code proves access to email, phishing-prone and not strong second factor; NIST does not accept email for out-of-band authentication under its assurance framework. Prototype can enroll via verified email code; public production identity must add stronger passkey/device binding or reviewed equivalent, and mandatory admin phishing-resistant MFA. Email alone cannot recover finance encryption keys. Decide recovery approach before release.

### 7.1 Separate account session from vault unlock
- Registration validates email, creates/reuses pending challenge, consumes it atomically, records legal acceptance, creates profile/referral exactly once. Passkey enrollment/sign-in with standard WebAuthn/platform libraries, validate signed challenge and associated domains, no DIY cryptography. Terms acceptance versioned.
- Access JWT proposed ~10–15 minutes, signed by rotated server keys; validate issuer/audience/expiry/algorithm/key id; no PII/roles beyond necessary. Opaque random refresh tokens hashed at rest, per-device rotation and replay detection; bounded session maximum and revocation. Mobile secure storage only; admin HttpOnly Secure SameSite cookies and CSRF; never localStorage secrets. No account recovery via insecure questions.
- App PIN is separate local credential, six digits proposed, secure keypad, no logs/analytics/screenshots, block trivial sequences; no server PIN. Salted memory-hard KDF (Argon2id, calibrated on supported devices) and OS-backed device key protect wrapped random vault key; avoid relying on six-digit PIN-derived encryption alone (offline brute-force risk). Use tested platform key wrapping and OS biometric authentication-bound keys when available; review fallback behavior; reject unsupported security configuration rather than fake protection. Secure retry persistent counter with exponential delay; proposed after 5 failures start backoff, never wipe automatically. Hardware-backed guarantees depend on actual device capabilities; rooted devices are higher risk.
- Generate random 256-bit DEK (CSPRNG); use SQLCipher key via platform secure path, separately derived subkeys for attachment encryption and key wrapping using standard KDF/context labels; do not reuse a key/nonce pair. Authenticated encryption AES-256-GCM or well-reviewed equivalent for files/backups, random unique nonces, authenticated metadata/version and atomic writes. Key changes rewrap where possible, rotate on security events via explicit migration/recovery. Lock: clear sensitive UI/state, close or restrict DB, discard key material best-effort; no clipboard access/automatic copies.
- PIN change requires old PIN/strong local recovery; biometrics optional, invalidate/re-enroll when biometric enrollment changes as platform supports. Forgot PIN path: identity verify + valid device/key recovery or restore encrypted backup with independent recovery secret; if neither, only explicitly confirmed fresh vault. No silent bypass, no OTP-derived DEK.
- Default unlock on app launch, after background/idle (proposed immediate background lock or user-configurable 30s–5min, never unattended sensitive reveal). Fresh local re-auth for reveal/export/backup restore/key settings. Reveal max 30 s, instantly remask on navigation or app-switch; protected screen capture on Android where supported; iOS overlay app-switch preview and detect capture where feasible; do not promise universal screenshot blocking. Optional device integrity warning, not security proof.

### 7.2 Data minimization and files
- No full card PAN, security codes/CVV, ATM/UPI PIN, passwords, OTPs, sensitive authentication data or raw bank credentials; optional encrypted account number is different from card PAN. Reject/avoid these fields in schema; never store a card photo intended to capture them. Encourage redaction of receipts. Last4 generally nonsecret but keep masked. Never expose full numbers in notification, widget, logs, admin, statement unless explicitly supported for bank accounts with informed consent (default no).
- Private files encrypted with per-file nonce/key version and owner context, names opaque; encrypted thumbnails or generate in memory; OS backup rules exclude live DB/key files, configured no accidental plaintext. Allow jpg/png and PDF by signature/content (not just extension), bounded sizes proposed 10 MB/file and count caps; sanitize filenames, no executable/HTML, validate import/archive paths against traversal, decompress caps, avoid unsafe external opening, low-storage graceful failure, no public writable access. Orphan cleanup on failed transaction; delete only linked files no longer referenced.
- No PII/finance in telemetry, exception context, screenshot recording, notification payload, prompts or URLs. Use allowlisted structured fields. Redact before logging; test redaction. TLS, secure OAuth redirect state/PKCE/system browser where appropriate. Device-specific Google sign-in credentials properly configured. Least-privilege roles, admin audit, restricted database network, encryption at rest/backups, dependency scanning.
- Consent and privacy UI state differences between account data on VPS, local encrypted data, Drive ciphertext, explicitly exported report copies and opt-in AI. Implement data minimization, server account export/delete and explicit local/Drive cleanup. Legal/store review before public launch (including relevant India data-protection obligations); no unsupported claims of compliance.

### 7.3 Threats and release checks
| Threat | Controls / required tests |
|---|---|
| Stolen unlocked/lost phone | auto-lock, OS-backed key policy, local retry limits, reauth, masked previews; background and resume tests |
| Offline PIN guessing / root | hardware/device binding + KDF, persistent retry, no plaintext key; explain residual root/forensic risk |
| OTP brute force/replay/enumeration | expiry, challenge-purpose binding, single-use atomic consume, distributed limits, generic responses, abuse tests |
| Session token theft | secure storage, rotation/reuse detection, revoke, short access lifetime, theft/race tests |
| IDOR/role abuse | principal-derived owner filters, RBAC, admin segregation, audit, negative authorization tests |
| SQL injection / malformed request | sqlc parameters, strict validation, size/time limits, fuzz tests |
| Data leak in logs/exports | allowlist and redaction, consent preview, no auto uploads, capture inspection |
| Backup tamper/corruption | AEAD integrity, manifest hash, version check, atomic restore/staging, wrong-key tests |
| Malicious PDF/import/AI text | file/type caps, safe parsing, no instruction execution, import preview, AI tool allowlist |
| Server compromise | no ledger on server, private PG, limited secrets/admin, rotation/incident plan; service metadata still at risk |
| Device cloning / wrong user restore | identity-bound vault, recovery secret, restore owner check, local isolation tests |
| DoS / cost abuse | ingress limits, request deadlines, auth quotas, email rate caps, outbox bounded retries, metrics |

## 8. Google Drive backup/restore design [A-08]

1. Connect via official OAuth with least required scope (Drive appData scope for hidden app-specific folder; optional visible user-export file via picker separately). Keep provider token local and securely stored; show connected account/disconnect. No broad Drive scope unless design changed.
2. Consistent snapshot while unlocked: close/checkpoint WAL or use a tested consistent DB backup API, ensure DB/attachment manifest agreement. Archive schema/version/owner vault ID/date/counts with integrity info; no plaintext files left in shared storage. Encrypted snapshot protected with random archive key wrapped by independent user-held high-entropy recovery key or strong passphrase with reviewed KDF. Never use 6-digit PIN alone; recovery secret displayed once and confirmation rehearsal. The local device key is not portable; server cannot retrieve recovery secret.
3. Encrypt/authenticate fully before upload. Use versioned envelope (magic, format, KDF/salt, nonce, wrapped key, ciphertext/auth tag, authenticated metadata). Authenticated manifest includes snapshot ID, schema, owner binding and file list/hash. Stream/chunk large files with reviewed format/unique nonces; no custom unsafe cryptosystem.
4. Upload resumable with constraints/retries. Verify successful upload and local manifest, record metadata/status; retain previous known-good backup (proposed last 3; configurable); avoid destructive overwrite on failure. Display backup size, date, receipt inclusion, progress/cancel. AppData can be removed by user/app unlink; no sole-copy guarantee. Offer portable backup and periodic restore rehearsal.
5. Restore: re-auth account + local security, OAuth, list available snapshots, choose, enter recovery secret, download to private staging; verify AEAD before parsing, bound file sizes and paths, compare owner/vault and schema, migrate safe copy, SQLite integrity + ledger invariant + attachment verify. Preview counts/balances locally; user confirms replace. Snapshot current vault first, atomic swap only after validation; rollback on failure/crash. Never auto-merge divergent backups; multi-device sync/merge is future separate design.
6. Background tasks are best-effort. If vault locked, only upload already-created encrypted snapshot; cannot open plaintext data or bypass app PIN. For fresh snapshot, wait until next unlock or prompt user. Respect platform constraints, Wi-Fi option and device storage. No fixed delivery time guarantee.
7. Backup settings delete selected backup through authorized Drive; disconnect does not necessarily delete; remote account deletion does not clean backup automatically if OAuth unavailable. Explain residual copies.

## 9. Report/export delivery, scheduled jobs and future AI [A-09]

**Reports:** immutable coherent local read snapshot; generate PDF/CSV using validated locale/currency/date range, include redacted metadata; safe file names, pages, totals, masked data, "user-maintained records." Keep temp file app-private, delete after share where OS allows; external copies user-controlled. Spreadsheet formula injection escaping for untrusted text, tests. Default own-device download/share or mail composer (actual send via user mail app, not silently). Password-protected PDF only after testing correct crypto/library and user-defined password, do not invent fake protection. 

**Get via email:** preferred first release system mail composer to verified own address with explicit file selection; app cannot claim delivery until observed. Optional direct server send: authenticated fresh confirmation, recipient verified or explicit consent, TLS, max size/rate, upload only selected PDF, temporary encrypted short-lived queue or synchronous stream, no financial content in durable logs/Postgres; discard bytes on send/failure/TTL. Mail provider/recipient may retain copies, disclose. Prefer encrypted report + separate password channel or time-bound secure delivery after review. Job status queued/sent/failed/delivery unknown, not "delivered" unless provider event supports it. Webhook signature/replay validation. Background report preferences can schedule reminder; actual direct sending only if user opted in and freshly generated eligible export available, respecting OS lock and limitations. No server can reconstruct daily statement from local data.

**Outbox:** create email jobs atomically with dependent account action. Worker claims via transactional row lock/lease (e.g. SKIP LOCKED), idempotency, retries with jitter/bounds, dead-letter/sanitized metadata, expiry; per-purpose email quotas. OTP expiry must be respected, don't send expired code. Redis/Asynq optional later; no double-send guarantees with unknown provider result, dedupe where supported. Local recurrence/reminders use unique occurrence IDs, idempotent confirmation.

**AI boundary:** phase P7. UI collects question or voice/receipt draft locally. Local typed tool registry (sumIncome, sumExpenses, categoryBreakdown, comparePeriods, searchRecords, createDraft) filters and calculates exact integers; output includes period, currency, query result count and local links. Model is explanation/extraction layer. Treat imported PDF/receipt/voice as untrusted data, ignore instructions; never expose arbitrary SQL/DB path/shell/network or raw secret. AI may suggest draft only; require review/explicit save via normal journal service. Cloud feature opt-in, show/redact minimal aggregate, no PAN/number/reference/PII by default; provider gateway authenticates/quotas/timeout, secret in server env, no raw finance persistence/analytics, review actual provider retention and contract, delete temporary request data. Local fallback and uncertainty labels. Use eval set: wrong totals, hostile receipt instructions, duplicate, unsupported language, date ambiguity, privacy leakage, model outages. No investment advice or trades.

## 10. Deployment and operations [A-10]

- Hostinger VPS (initial estimate 2 vCPU, 4–8 GB RAM, adjust by testing, no guaranteed user capacity). Ubuntu LTS; Nginx reverse proxy / TLS for API and separate admin domain. Direct native deployment (systemd-managed Go API/worker binaries, Next.js admin service, private local PostgreSQL NOT publicly bound — Docker/Compose is not required). DNS/TLS renewal and proxy body/request rate limits; inbound firewall 80/443 and restricted SSH keys; dedicated unprivileged OS users, least privileges, patching.
- Native local development uses local PostgreSQL (`valufi_dev`), Go, Flutter, and Next.js directly — no Docker Compose required. Automated CI uses a disposable PostgreSQL service container in GitHub Actions (`server-ci.yml`). Staging uses isolated secrets and DB; no production financial sample; prod release uses exact pinned artifact tags. .env.example names only: APP_ENV, PORT, DATABASE_URL, JWT_SIGNING_KEY_REF, AUTH_RP_ID, AUTH_ALLOWED_ORIGINS, OTP_HMAC_KEY_REF, EMAIL_PROVIDER/SECRET_REF, ALLOWED_ORIGINS, SMTP_FROM, LOG_LEVEL, PUBLIC_BASE_URL, backup secret refs. Never commit credentials, never print env.
- CI/CD governance (planned independent GitHub Actions workflows — do not activate live production deployment without owner approval):
  - **Server workflow** (`.github/workflows/server-ci.yml`, path filter `server/**`): `permissions: contents: read`, `persist-credentials: false` on checkout, `gofmt -l .`, `go vet ./...`, `go test -race ./...` against a disposable PostgreSQL 18 service container (never production), migration validation/roundtrip (`goose v3.30.2`), `sqlc v1.31.1` drift check (including untracked generated files), `go test -race -tags=integration ./...`, `go build ./cmd/...`, and vulnerability scanning (`govulncheck v1.11.0`, verified clean after targeted `x/net v0.64.0` and `quic-go v0.59.1` upgrades).
  - **Flutter workflow** (`.github/workflows/mobile-ci.yml`, path filter `mobile/**`): `dart format --set-exit-if-changed lib test`, `flutter analyze`, `flutter test`, Android debug build; iOS build on macOS runner when enabled.
  - **Admin web workflow** (`.github/workflows/admin-ci.yml`, path filter `admin-web/**`): `npm ci`, `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`.
  - **Branch & PR policy:** protect `main`; use short-lived feature branches (`feat/`, `fix/`, `docs/`, `chore/`); require PR review and passing relevant CI checks before merge; never commit secrets or `.env` files.
  - **Staging, production approval & rollback:** staging deploys only from verified builds using isolated staging secrets/DB. Production deployment requires explicit owner approval via protected environment gate, pinned immutable artifact tags, backward-compatible migrations run as a dedicated pre-release step, post-deploy `/health/ready` verification, and documented rollback to the prior artifact/DB backup snapshot.
- Structured logs with request id, route, latency, status, safe actor/event ID; no full emails or secrets. Metrics HTTP error/latency, PG pool saturation, queue age, delivery failure/rate limit, uptime, disk, admin security; opt-in redacted crash monitoring. Alert on spike in auth failures, outbox backlog, backup failure, disk capacity, TLS expiry; no financial analytics server-side.
- Server backups: encrypted PostgreSQL metadata backups to restricted offsite storage (retention policy, keys separately protected) + tested restore regularly; different from user's Drive backup. Suggested starting RPO 24h/RTO 4h as targets subject to testing. Health checks, deploy canary/staging, incident playbook revoke keys/sessions, rotate provider secrets, investigate safe audit events, notify affected users as required.
- Privacy incidents and account compromise: isolate system, preserve sanitized audit, revoke affected session families, rotate credentials, stage recovery, communicate truthfully. No blanket "bank-grade" claim before independent review/security testing. Legal consent, store listing and permissions review before launch.

## 11. Primary implementation references [A-11]

These resources informed proposed safeguards; check current APIs and package compatibility at implementation time:
- OWASP MASVS and storage/auth/crypto controls: https://mas.owasp.org/MASVS/
- NIST SP 800-63B: https://pages.nist.gov/800-63-4/sp800-63b.html (email weakness and rate limiting; do not claim compliance)
- OWASP MFA guidance: https://cheatsheetseries.owasp.org/cheatsheets/Multifactor_Authentication_Cheat_Sheet.html
- OWASP ASVS: https://owasp.org/www-project-application-security-verification-standard/
- Android Keystore: https://developer.android.com/privacy-and-security/keystore
- Google Drive app-specific data: https://developers.google.com/workspace/drive/api/guides/appdata
- Android WorkManager periodic work: https://developer.android.com/reference/androidx/work/PeriodicWorkRequest
- Apple background task guidance: https://developer.apple.com/documentation/uikit/using-background-tasks-to-update-your-app
- PCI SSC on sensitive card verification data: https://www.pcisecuritystandards.org/faqs/1319/
- OWASP upload validation: https://cheatsheetseries.owasp.org/cheatsheets/File_Upload_Cheat_Sheet.html
- Go: https://go.dev/doc/ ; Flutter: https://docs.flutter.dev/ ; Gin: https://gin-gonic.com/docs/ ; sqlc: https://docs.sqlc.dev/ ; PostgreSQL: https://www.postgresql.org/docs/ ; Google Drive APIs: https://developers.google.com/workspace/drive/api/guides/about-sdk

**Release caveat:** technical safeguards are proposed controls. Security depends on implementation, OS capabilities, tested libraries, key recovery, provider handling, threat modeling and independent verification; no certification or finished operational services currently claimed.
