# ValuFi — Implementation Roadmap & AI Coding Agent Playbook

**Document ID:** VF-PLAN | **Revision:** 1.0 | **Status:** proposed plan; no repository/source implementation verified | **Owner:** Toshak Sharma

> **AGENTS: START HERE.** This is the navigation index, phase board and engineering contract. Do not load all other docs for each task. Search only relevant headings/IDs then inspect existing code/tests. Check actual repository state; checkbox/status is a plan until evidence exists.

## 1. Context capsule (read on every new coding task) [R-01]

ValuFi (Value + Finance), tagline Value Your Money, is a premium public multi-user **local-first finance tracker and digital record vault**, not a banking/payment service. Flutter/Riverpod + Go/Gin + PostgreSQL/sqlc/pgx/Goose + Next.js admin; deploy Go/API/admin/PG on Hostinger VPS via Docker Compose/Nginx. No Supabase. Flutter private financial data uses per-identity encrypted Drift/SQLCipher and encrypted attachment files; server stores identity/referrals/devices/session/config/support/admin metadata only. Manual financial balances; journal/ledger exact integer minor units, no transfers counted as income/expense. Minimal signup name/email/optional code/consent; email verification, stronger sign-in path, local 6-digit PIN and optional biometrics; mask optional bank account details (fresh reauth), card last-four only, never CVV/PAN/ATM or UPI PIN/credentials. User-controlled encrypted Drive backup + portable recovery key; restore must validate and replace atomically. Reports computed and generated locally; email composer or explicitly selected transient send only. Future AI uses local deterministic aggregates/opt-in minimized payloads and draft confirmation, no finance sync. UI emerald/mint logo from Brand Kit, Manrope typography, accessible responsive light/dark, short purposeful animations. No dummy production metrics, dead buttons, hard-coded business preferences or security bypass. Feature-gate incomplete modules. Implement only assigned phase/task, write tests, show actual verification and limitations.

## 2. Documentation lookup map (context budget) [R-02]

| File | Owns | Search first for |
|---|---|---|
| [01_PRODUCT_REQUIREMENTS.md](01_PRODUCT_REQUIREMENTS.md) | product, features, finance business rules | P-01 identity; P-02 fixed decisions; F01–F12 features; P-05 calculations; P-06 nonfunctional; P-07 deferred |
| [02_ARCHITECTURE_SECURITY.md](02_ARCHITECTURE_SECURITY.md) | system stack, storage boundary, Go & Flutter structure, database, API, crypto, backup, hosting | A-01 stack; A-02 boundary; A-03 layout; A-04 cloud schema; A-05 local ledger; A-06 APIs; A-07 security; A-08 restore; A-09 reports/AI; A-10 deployment; A-11 sources |
| [03_MOBILE_UI_UX.md](03_MOBILE_UI_UX.md) | native brand, screens/navigation, UI tokens, components, motion, accessibility | U-02 assets; U-03 tokens; U-04 routing; S01–S58 screen inventory U-05; U-06 dashboard; U-07 components; U-08 motion; U-09 responsive; U-10 tests |
| [04_ROADMAP_AGENT_PLAYBOOK.md](04_ROADMAP_AGENT_PLAYBOOK.md) | phase gates, work protocol, status, QA and decisions | R-01 context; R-03 phase plan; R-04 test matrix; R-05 agent contract; R-06 status; R-07 decisions |

**Examples of selective context:**
- Signup/referral: PRD F01/F02, ARCH A-04/A-06/A-07, UI S03–S07/S45, phase P1.
- Add expense/transfer: PRD F04/F05/P-05, ARCH A-05, UI S13–S16, phase P2.
- Dashboard/target: PRD F03/F07/P-05, ARCH A-05, UI S11/S27/S32/U-06/U-08, phase P3.
- Statement/email: PRD F08, ARCH A-09 and A-05, UI S29–S31, phase P4.
- Backup/restore: PRD F09, ARCH A-07/A-08, UI S42–S43, phase P5.
- Admin: PRD F10, ARCH A-04/A-06/A-07/A-10, UI U-09, phase P1/P8.
- AI assistant: PRD F12, ARCH A-09, UI S55, phase P7.

**Suggested root AGENTS.md pointer** (created at repo root; keep short and do not duplicate full specs):
```md
# ValuFi — Agent & Engineering Standards
Read docs/04_ROADMAP_AGENT_PLAYBOOK.md sections R-01, R-02, R-05 and current phase R-06 first.
Read only referenced sections of the other three docs for the requested task.
Go backend directory is server/ (module valufi/server), not backend/.
Financial data is local encrypted; no Supabase, no remote finance CRUD, no credential storage.
Treat existing code/tests and approved decisions as reality. Ask before scope/security changes.
Implement small tested increments; update phase status and report validation honestly.
```

Suggested search: `rg -n 'F04|F05|P-05|A-05|S13|P2' docs/` then open only relevant range. Read nearest existing repository AGENTS.md and local conventions first. Full docs load appropriate only for cross-cutting architecture review or initial planning. No duplicate file trees/mega prompts or copy-pasting specs into every AI request.

## 3. Delivery phases [R-03]

Phases are dependencies, not promised dates; estimates require repo/device/hosting and capacity audit. Mark each small ticket with phase, product IDs, screen IDs, acceptance tests. Initial build P0–P5 is the core public product, P6/P7 advanced, P8 public hardening/release. Security checks at every phase, not postponed to P8. Admin foundation ships P1, further functionality P6/P8. P5 depends on correct ledger/export architecture. Use stable branch/working slices; no broad code generation without tests.

| Phase | Goal / dependencies | Scope | Exit gate |
|---|---|---|---|
| P0 | Foundation and spikes | repo, Go/Flutter/admin skeleton, dev PG, CI, design tokens/assets, SQLCipher/secure key proof, local test ledger, OAuth & reporting feasibility | runnable health + basic brand/locked screen; real encrypted DB wrong-key test; reproducible builds/CI baseline |
| P1 | Identity/security/profile/referrals | signup, OTP, stronger sign-in/passkey policy, device sessions, PIN/biometric lock, preferences, profile, unique referral, admin minimal | verified signup and concurrent referral uniqueness, OTP replay/rate limits, auth isolation, offline unlock, no sensitive leaks |
| P2 | Core money operations | journal engine, accounts/cash/cards, categories, income/expense/transfers/refunds, history/search, receipts protected local storage | exact accounting fixture, atomic posting/reversal, 100k load test baseline, masked bank number, no finance server calls |
| P3 | Dashboard, goals & insights | graphs, monthly target, savings/budgets, pending payments/client/project, due/recurring/reminders | dashboard matches ledger/report fixtures, period edge cases, partial payment correct, notification permissions, responsive/motion QA |
| P4 | Statements & document workflows | reports daily→custom, PDF/CSV, preview/download/share/email composer, invoice PDF, optional direct email guarded | golden report totals, PDF opens, masking, user-controlled destination, email statuses, no durable financial upload |
| P5 | Backup, restore & data lifecycle | encrypted Drive/portable snapshots, status/preferences, recovery, restore staging/rollback, deletion/trash, backup permissions | successful new-device restore and wrong key/corrupt/wrong user/older versions tests; rollback; actual on-device secure key policy |
| P6 | Financial depth & admin expansion | loans/EMIs/udhaar, investments/manual net worth, subscriptions, custom fields, workspaces, import, language, admin config/support/metrics | correct liability/valuation logic, opt-in imports, scope isolation, no remote ledger, admin least-privilege |
| P7 | AI & smart automation (optional) | deterministic insights first, OCR, voice draft, local query tools, consented cloud assistant, category/anomaly hints | offline fallback, numerical correctness, prompt-injection & privacy eval, confirmed draft only, quota/kill switch |
| P8 | Production readiness and launch | full threat review, performance, device QA, accessibility, migrations/restore, staging/prod, monitoring, store, legal, support/rollback | evidence-backed release checklist, critical/high security issues resolved, recovery drills, name/legal clearance; owner approval |

### P0 — foundation & compatibility (F01/F03/F05, U-02–U-04, A-01–A-03)
1. Inventory repo before creating files; use proposed folder structure only if repo not already organized. Setup Flutter SDK, Go SDK, Node tooling, Git, PostgreSQL Docker (no hardcoded credentials).
2. Initial API /health/live, /health/ready with test, config via env, pgx pool, goose migrations and sqlc workflow. Docker Compose local PostgreSQL, example env, health checks, basic Nginx config for staging later. Admin base app builds without production credentials.
3. Flutter app router/route guards, theme light/dark, ValuFi Brand Kit icons/splash, localization foundation, Riverpod composition, Error/Result/Money/Clock types, secure boot states and sample non-financial settings. Debug-only fixtures.
4. Spike actual encrypted SQLite native provider on Android and iOS supported builds, test encrypted DB header/incorrect key, secure keys with OS policy/biometrics, locked/open lifecycle, attachment AEAD; confirm plugin licenses/version compatibility. If cannot prove encryption, stop P2.
5. Small pure ledger prototype with invariant property tests (P-05), time/date/money parser and migrations. No insecure temporary real-data stores.
6. CI format/lint/tests/build and docs linking, dev README commands tested. Record exact tool versions, platform constraints, config secrets placeholders, no fake output. Confirm naming/layout conventions and public-release auth recovery design. OAuth/Drive/email feasibility mock only.

### P1 — signup, auth, profile, referrals & admin base (F01,F02,F10; A-04,A-06,A-07; S01–S10,S44–S49)
- Cloud migrations users/profiles/preferences/legal/challenge/devices/session/passkeys/referrals/outbox/audit; tests uniqueness and transaction rollback. Minimal signup flow optional referral; normalize and validate inputs, versioned consent, secure challenge delivery, generic errors, resend/expiry and attempt caps.
- Strong auth registration/sign-in (passkey/device binding reviewed), access/refresh token rotation/reuse, revocation, secure key storage and error handling; Google provider separately feature gated. Do not label email-only MFA.
- Mobile PIN/confirmation, secure wrapping, retry backoff, optional biometric, fresh reauth/lock guards, app background/privacy masking, account switch/retention/recovery. Test offline daily use and cloud reauth.
- Profile dynamic completion, editable optional details, security checklist separate, referral code generation/share + converted counts, settings and support skeleton.
- Admin minimal login MFA, owner/admin/read-only roles, safe users/referrals listing and audit, no finance data. Legal/privacy explain local vs server; no public release before security design verified.
- Exit: integration auth/race/referral tests, no enumeration, invalid/expired/used OTP rejected, second account isolated, failed biometric/forgot PIN behavior, no hidden secrets/logs, UI accessibility and dark mode.

### P2 — financial ledger and recording (F04,F05; A-05/A-07; S12–S26/S50)
- Drift migrations with ledger accounts, journals, entries, categories, payment methods, financial account metadata, local state, attachments and tests. Use encrypted vault per owner. No REST finance endpoints.
- Opening balances, bank/cash/physical wallet, card metadata last4 and liability account, expense/income, transfers/fees, repayment, refund/reversal, reconciliation, archive. Validate dates, amounts, classes, active accounts, currency/safe ranges, duplicate prevention.
- Transaction quick add with default date/account/category; notes/UTR optional, tag/category custom, attach camera/file safely, edit/duplicate/reverse/trash. Search/filter/pagination, detail and account history.
- Dashboard basic actual totals from central query and consistent calculator. Show empty states from real data. No hardcoded balances.
- Exit: exact PRD fixture, no double-count bank withdrawals/repayments, property-based balanced entries, crash during post atomic, rollback migrations, encrypted receipt restore prep, two identities isolated, no network when entering financial operations.

### P3 — dashboard, targets, insights and pending (F03,F06,F07; S11,S27–S28,S32–S41)
- Implement home cards, period/month compare, filters, hide amounts, chart drilldowns and reorder. Currency/date formatting and stable query results. Chart empty/negative data and data tables.
- Target and savings/budget CRUD; accurate progress and remaining, zero/unset target, time boundary, carry/clone, rate when income zero; goals allocation not asset; category budgets and configurable warnings.
- Clients/projects, receivable/payable minimal with partial/full confirmation linking payment journal, overdue aging, reminders and user-confirmed invoice follow-up. Recurrence templates/dedup occurrence and subscriptions preview.
- Local notifications permission/quiet hours/snooze/tz, no money text by default. Optional notification inbox. Fast, accessible animation with reduced-motion test.
- Exit: income 15k/target25k → 60%/10k remaining fixture; pending separate; monthly/week/FY boundaries, actual metrics match drilldowns, UI text scale 200%, dark/light and no jank regression.

### P4 — statements, receipts, invoices, email (F08/F06; A-09; S29–S31/S39)
- Shared statement query snapshot and renderer with date/account/filter choices; opening/closing/running account balance, income expense net savings, transfer totals, pending separate, audit generation timestamp/filters and user-maintained label.
- PDF local preview, PDF save picker/share, CSV with injection-safe cells, receipts inclusion optional and redacted defaults; file/temp cleanup/cancel/low storage handling, PDF fonts and multi-page overflow QA.
- Email via platform composer first: verified address prefilled, user sees attachment and sends manually. Optional direct provider endpoint only after approved temporary processing, explicit consent/reauth, file checks/limits, provider handling, idempotency and delivery status. No server-generated finance report.
- Invoice local sequence, lines/discount/tax as validated numbers, PDF and pending link, not automatic income. Daily/weekly/monthly report reminders; no exact background sends or bypassing lock.
- Exit: all period filters match UI totals, statement opens across pages/fonts, masks, no attachment leaked to logs/disk/server, correct statuses under cancellation/failed provider, CSV formula tests.

### P5 — encrypted recovery and backup (F09; A-08/A-07; S42–S43/S47/S50)
- Official limited-scope Google OAuth/config, connect/disconnect, consistent snapshot, encrypted manifest, independent recovery secret, validate archive, private staging, version & format metadata, backup now and portable file export.
- Retain previous good snapshots, resumable/retry, real progress/status, optional schedule/wifi/receipt inclusion, no background vault unlock. Handle user removed appData folder, quota, expired OAuth, interrupted upload.
- Restore wizard: verified identity/key, authenticated owner/manifest/version, date/count preview, migration, integrity and ledger checks, pre-restore encrypted backup, atomic swap/rollback. Test new clean device and forgotten PIN/secret outcomes. No silent merge.
- Data privacy controls: local delete, account delete request, residual copies/Drive handling, trash retention, support diagnostics preview, export metadata vs local reports. Document actual server retention.
- Exit: repeated restore fidelity including files, wrong key/tampering/corrupt zip/schema/newer version/traversal/low storage/wrong owner cases, successful rollback after simulated crash. Backup failure never destroys latest good copy. No keys/raw archive on VPS.

### P6 — advanced finance + operator tools (F06,F10,F11; S51–S58)
- Loans & payables, principal vs expense and installment exact arithmetic, manual net-worth/asset valuations with dates, subscriptions recurring, goals/fiscal filters, custom fields/tags, local workspaces, language and charts. Multi-currency only after approved accounting/FX posting design; no silent cross-currency sums.
- Import CSV preview/map/dedupe/staged transactions, OCR integration preview; prefer exact amount and explicit user confirmation. Add invoices/project profitability, Excel exports if validated, optional widgets privacy and accessibility, notification permissions.
- Admin RBAC, versioned feature flags, support, announcements, audit, metrics safe aggregates, deletion processing, verified legal versions, session management; no access to local vault. Feature flags cached safe defaults, finance remains local.
- Exit: advanced fixtures, workspace isolation, safe imports, admin auth/tamper tests, localized/RTL-ready layout, no fake subscription/payment/market data.

### P7 — future AI, intelligence & automation (F12; A-09; S55)
Subphases, each feature individually gated:
- P7a rules engine (no LLM): comparison, top sources/categories, recurrence detection, goal forecast simple estimate, budget threshold and duplicate suggestion.
- P7b on-device OCR/manual receipt and voice-to-transaction draft; dates/amounts/confidence, redaction, language ambiguity, require review Save. Never auto-record or upload scans.
- P7c read-only local aggregate tools and natural language renderer: exact Money result from DB, approved date/filter, answer links to source filtered records, show uncertainty. Example "December mein highest paying client?" → explicit period, local sums, answer based on records.
- P7d optional cloud provider abstraction (Go gateway) only after consent/privacy review; minimal sanitized aggregate payload, no finance persistence, token quota, timeout, provider opt-out/kill switch, safe prompt handling. Provider can change, don't hardcode API keys or vendor guarantees.
- P7e suggested budgeting/category/anomaly/summary, user correction and draft workflows. No model writes arbitrary DB queries or submits payments, no personalized investment actions. No use of sensitive account numbers in prompts.
- Exit: deterministic exact answers vs fixture, privacy/redaction test, hostile document prompts ignored, user approval every write, no cloud call from opt-out, offline fallback, latency/cost budget approved, model and data handling evaluation evidence.

### P8 — production release
- Harden onboarding/auth recovery, security review against MASVS/ASVS, secret rotation/incident runbook, dependency scans, RBAC negative tests, provider retention/consent, data deletion flows, privacy policy/terms and trademark/domain/store checks. No claim of certification unless earned.
- Staging Docker deploy, TLS/reverse proxy, PostgreSQL private network, backups and restore drill, rate limits/load test/monitoring, CI/CD rollback. Mail authenticator domain and provider webhook tests; Google OAuth configuration verified. VPS size based on measured metadata workload.
- Real Android devices and iOS if shipped: launcher/splash, biometric, encryption, offline, backup, import/export, screen reader, reduced motion, long amounts/large text, release APK/AAB signing, store screenshots/metadata, permission declarations. Production admin MFA audit and least privilege.
- Launch in stages/internal beta first, bug triage and feature flags. Owner reviews evidence and outstanding limitations, then authorizes public release. No unresolved critical/high findings; security claims modest and accurate.

## 4. Test matrix and definition of done [R-04]

Treat IDs as regression baseline. Unit tests for pure logic, integration for DB/API/auth, widget/golden for Flutter and admin, device QA for platform crypto/notifications. Use synthetic data only. Actual test output, not assumptions.

| Test ID | Scenario | Expected |
|---|---|---|
| T01 | ₹100.10 + ₹0.20, max bounds/invalid input | exact 10030 paise, reject overflow/invalid precision |
| T02 | full PRD journal fixture | exact income/expense/cash/liability/target totals |
| T03 | transfer bank→cash, fee, card repayment | transfer neutral, only fee/interest actual expense |
| T04 | refund and posted correction/undo | reversal included once, original+correction net correct |
| T05 | failed mid-journal write / app killed | no partial entries or stale cache, integrity preserved |
| T06 | two partial payments concurrent/duplicate | actual income once, outstanding correct; prevent over-allocation |
| T07 | month-end, leap dates, midnight, time zone/week/FY | correct range and recurrence once |
| T08 | target unset/zero/overachieved/net negative | clear N/A or exact numeric state, clamp only visual |
| T09 | no income / negative savings / archived accounts | no invalid rate, historical totals preserved |
| T10 | filter/activity vs PDF totals and running balance | same ledger scope, consistent opening/closing |
| T11 | duplicate CSV/recurrence/import retry | reviewed dedupe, idempotent posting |
| T12 | signup/referral unique collision/self-referral | uniqueness enforced, optional invalid code can skip |
| T13 | expired/reused OTP, brute guesses, enumeration, resend | reject, rate limit, generic output (no account leak) |
| T14 | refresh replay/expired/revoke | session family revoked/valid rotation; scoped device behavior |
| T15 | cross-user API and local profile switch | denied, no prior vault UI/row/file leakage |
| T16 | wrong PIN/retry/app background/deep link/biometric change | durable backoff, lock, remask, no bypass |
| T17 | incorrect local database key/unencrypted DB check | fails closed, no plaintext fallback |
| T18 | card fields, vault masking, screenshot/app switch | no PAN/CVV/OTP credentials, reauth and timed remask, platform limitations clear |
| T19 | attachment invalid type/oversize/malicious filename/low disk | rejected safely, no plaintext temp/orphans |
| T20 | PDF multipage/long text/Unicode/filters/empty | valid readable PDF, totals/disclaimer, no clipped rows |
| T21 | CSV untrusted formula/text | escaped correctly, no executable spreadsheet formula |
| T22 | direct email provider fail/timeout/duplicate | truthful state, rate/dedupe/temporary bytes cleaned, disclosure |
| T23 | backup full valid on new device | matching ledger, attachments, config and recovery |
| T24 | backup wrong key/manifest changed/wrong owner/unsupported schema | safe failure; current vault unchanged |
| T25 | restore interruption/low space/malformed paths | rollback retained backup, no partial replace or traversal |
| T26 | locked vault during scheduled work | no unlock bypass; retry/skip with visible status |
| T27 | notification permission deny/offline/reschedule | non-blocking, no private amounts by default |
| T28 | admin restricted role/IDOR/export | fail server-side, safe audit, no finance data |
| T29 | privacy toggle/200% text/320dp/TalkBack/dark | masked amounts incl semantics; no clipping or inaccessible controls |
| T30 | reduced motion/app transitions mid-lock | no animation-dependent functionality, secure immediate lock |
| T31 | 100k records/long list/report/load & jank | benchmark measured, indexes and memory bounded |
| T32 | API unavailability/invalid config | local encrypted journal works; cloud errors explain recovery |
| T33 | AI prompt injection in receipt/opt-out/uncertain amount | no secrets/remote call without consent, manual confirm, correct fallback |
| T34 | account deletion & remaining backups/export copies | transparent scope, user-confirmed deletion, no false remote wipe |
| T35 | server backup restore/migration rollout & rollback | reproducible metadata recovery, no cross-environment secrets |

**DoD per ticket**:
- Scope/requirements and acceptance IDs referenced; minimal diff, code follows current conventions, no unrelated reformat/refactor.
- Financial operations transactional and exact; data boundary reviewed; security and input validation implemented, no secrets/PII leaked.
- API OpenAPI/migration docs updated if changed, migrations include tested forward path and safe rollback plan; no manual production DB edits.
- UI states, responsive accessibility/theme/motion and privacy behavior verified; no mock data/fake CTA in release.
- Run relevant tests/lint/format/build, record command + result + device/fixture; distinguish tests not run and why. Do not claim complete solely from generated code.
- Update current phase checklist/status and decisions if changed; notify owner of blocker, tradeoffs and any unverified integration.

## 5. AI-agent workflow and guardrails [R-05]

**Every task:**
1. Read nearest repository instructions, this doc R-01/R-02/R-05/R-06; inspect Git status and actual related files before changes. Do not overwrite existing user work. If root layout differs from proposal, integrate with existing code; record decision.
2. For user's task identify phase/feature/screen/test IDs. Open only matching ranges from specs; prefer search/bounded reads. For unknown library APIs, consult official docs for installed versions. Do not invent packages, APIs, dependency versions or credentials.
3. Create a small plan with files, acceptance and risks; ask owner if scope changes security boundary, account recovery, money calculations, remote services or policy. Implement one vertical slice when possible (migration→domain→API/UI→tests). No parallel edits to same schema unless coordinated.
4. Protect constraints: no Supabase; no NestJS; no cloud finance CRUD; no floating-point money; no server PIN or reversible OTP; no PAN/CVV/UPI PIN; no hardcoded actual credentials; no telemetry of financial values; no false bank security assurances. Keep demo/debug seeds out of production. No use of user finance data in test fixtures.
5. Use existing code patterns. Do not overengineer microservices or Redis for initial simple needs. Add dependencies only when justified, review licenses/security/compatibility, preserve lockfiles. Generate sqlc and Flutter generated files from sources (don't patch generated outputs).
6. Verify behavior and tests; if integration requires external provider credentials/approval, use mock/fake transport marked dev-only and clearly report live unverified. No phantom success. Do not deploy, create paid services or modify production DB without owner approval. No destructive commands or deleting unrelated local data.
7. Return compact response: status, features implemented, changed paths, test output, limitations, next task. Update only status/decision/change entry below (not entire docs); avoid duplicating specs in chat.

**Task request template for Toshak or agent supervisor:**
```text
Task: [small feature]
Phase / IDs: P2, F04, S13, T01/T05
Read: docs/04... R-01,R-02,R-05,R-06; docs/01... F04/P-05;
      docs/02... A-05; docs/03... S13/U-07.
Current repository evidence: [paths / current behavior]
Scope: [add/change only]
Acceptance: [observable results and tests]
Do not change: privacy boundary, unrelated modules.
Output: changed paths, tests run/results, blockers, updated phase board.
```

**Context compression after completed task:** append only a concise durable handoff to R-06: phase/task, source paths, behavior verified, command results, open issues, next recommended ticket. Store large logs as test artifacts separately rather than duplicating here. If another agent resumes, read only this handoff + referenced source and relevant spec; not previous chat history. One master decision source prevents conflicting duplicated instructions. Keep current phase board accurate; mark done only after gate evidence, use NOT_STARTED/IN_PROGRESS/BLOCKED/VERIFIED. No estimated progress from code line counts.

8. **Branching, CI/CD & release discipline:** work on short-lived feature branches (`feat/`, `fix/`, `docs/`, `chore/`), open focused PRs with passing relevant CI checks (`server-ci.yml`, `mobile-ci.yml`, `admin-ci.yml` planned independently with path filters). CI tests must use disposable test databases, never production. Never commit `.env` or secrets, never configure live production deployment without owner approval, and never run automatic Git commits/pushes. Staging deploys precede production; production requires explicit owner approval, pre-release migration validation, post-deploy health check, and rollback readiness.

**Example commands** (from actual repo root after setup; adjust to scripts that exist):
```bash
cd server
gofmt -l .
go vet ./...
go test ./...
go test -race ./...
go build ./cmd/...
# sqlc generate, goose status/up using approved dev database config (never production)
cd ../mobile
dart format --set-exit-if-changed lib test
flutter analyze
flutter test
# flutter test integration_test (on supported real emulator/device)
# flutter build apk --debug or release CI
cd ../admin-web
npm ci
npm run lint
npm run typecheck
npm test
npm run build
```
Do not run prod migration/deploy without explicit authorization. CI format check should be non-mutating (e.g. gofmt -l) rather than modifying unrelated files. Keep secrets outside command examples.

## 6. Current implementation board [R-06]

**Initial baseline at spec creation:** no actual application repository or implementation reviewed. ValuFi name/logo kit delivered previously; coding not confirmed. All phases below are **NOT_STARTED** until verification.

| Phase | State | Evidence / blocker | Next issue |
|---|---|---|---|
| P0 | VERIFIED | PR #1 (`31b75a5`), PR #2 (`73415d1`), PR #3 (`1f3241e`) merged into `main`; `Server CI`, `Mobile CI`, and `Admin Web CI` passed. *(Outstanding platform QA preserved: P0.03 manual device icon/splash check, P0.04 iOS Keychain/SQLCipher verification pending macOS/Xcode.)* | P1 active |
| P1 | IN_PROGRESS | **Module A** (`feat/identity-registration` @ `5552e6b`, pushed for PR #4); **Module B** (`feat/email-otp-verification`, uncommitted pending approval): `verification_challenges` migration (`20261221000200`), CSPRNG OTP + domain-separated HMAC-SHA256 verifier (`internal/otp`), `EmailSender` + ValuFi template + fake adapter (`internal/email`), transactional `FOR UPDATE` signup/resend/verify service & API v1 routes (`internal/auth`), all unit/integration tests & `govulncheck` clean | open/merge PR #4 (`feat/identity-registration`), then approve commit/PR #5 (`feat/email-otp-verification`) |
| P2 | NOT_STARTED | depends encrypted DB/key proof | local money/journal tests |
| P3 | NOT_STARTED | depends P2 | dashboard and target |
| P4 | NOT_STARTED | depends P2/P3 query correctness | reports/PDF export |
| P5 | NOT_STARTED | depends encrypted vault/versioned schema | Drive backup/recovery |
| P6 | NOT_STARTED | optional advanced after core | review feature priorities |
| P7 | NOT_STARTED | future opt-in; depends privacy and core data | deterministic insights before LLM |
| P8 | NOT_STARTED | depends release scope completed and tested | release checklist |

**Immediate first tickets (P0):**
- [x] P0.01 Inventory/create monorepo and docs folders; preserve existing files. Decide root module names (`valufi/server` in `server/`), add root `.gitignore`, `server/.env.example`, and concise root `AGENTS.md`.
- [x] P0.02 Verify Go toolchain, pin compatible server tool versions (`goose v3.30.2`, `sqlc v1.31.1`, `govulncheck v1.11.0`), health API, Goose migration roundtrip, `sqlc` generation, PostgreSQL integration test, and `.github/workflows/server-ci.yml`. **Remotely verified:** Server CI run `50655108171` (`success`) on commit `11309a7`.
- [x] P0.03 Import branded asset variants, theme and safe boot/routes; validate native icons and splash. **Merged via PR #1 (`31b75a5`); Mobile CI (`50659068171`) and Server CI (`50659068092`) passed.** *(Manual visual QA of adaptive launcher icon clipping/splash on device and iOS Xcode icon cleanup remain noted.)*
- [x] P0.04 Implement/verify local encrypted DB plus key wrapping and migration spike on emulator/device; document threat-model limits. **Merged via PR #2 (`73415d1`); Mobile CI (`50663113618`) passed.** Genuine SQLCipher `4.18.0 community` + Android Keystore + two-process restart (`PID 8723` → `9561`) verified on `I2302`. *(iOS Keychain/SQLCipher dylib remains pending macOS/Xcode.)*
- [x] P0.05 Define Money/Clock/date and balanced ledger pure unit tests; create PG migrations/sqlc baseline; no server finance schemas. **Merged via PR #3 (`1f3241e`).**
- [x] P0.06 CI workflows and admin foundation, test and record evidence, confirm auth/passkey/recovery architecture with owner. **Merged via PR #3 (`1f3241e`; `Admin Web CI` & `Mobile CI` passed).** *(Docker/Compose removed per owner plan; native local dev adopted.)*

**Handoff log (append on each verified task):**
- Initial: four specification files prepared; brand kit exists separately. No commands against actual app repo run. First task P0.01.
- 2026-12-20 — P0 Go server foundation & engineering standards (`server/`):
  - Added root `.gitignore`, `server/.env.example` (placeholders only), and root `AGENTS.md`.
  - Implemented `server/internal/config` (typed env config + secret-safe validation), `server/internal/platform/logging` (`slog` with sensitive-key redaction), `server/internal/platform/database` (`pgxpool` with sanitized errors), `server/internal/httpx` (API v1 JSON envelopes/codes), `server/internal/middleware` (request ID, security headers, safe access log, panic recovery), `server/internal/health` (`/health/live`, `/health/ready` + `/api/v1` aliases), `server/internal/server` (Gin router + 404/405 handlers), and `server/cmd/api/main.go` (graceful shutdown).
  - Added tests in `config_test.go`, `logger_test.go`, and `router_test.go`.
  - Updated `docs/02_ARCHITECTURE_SECURITY.md` (`backend/` -> `server/`, CI/CD workflows & PR/release/rollback policy) and `docs/04_ROADMAP_AGENT_PLAYBOOK.md` (`cd backend` -> `cd server`, engineering standards).
  - Verified with `go version` (`go1.27.5 windows/amd64`), `go mod tidy`, `gofmt -l .` (clean), `go vet ./...` (exit 0), `go test -v ./...` (all pass: `config`, `logging`, `server`), `go build -o bin/api.exe ./cmd/api` (exit 0).
  - Open/not run: `go test -race` not run; live startup against PostgreSQL `valufi_dev` not run automatically; Goose migrations, `sqlc`, GitHub Actions YAML files, Flutter, and admin-web not started.
  - Next recommended task: run live `/health/live` & `/health/ready` smoke check against local `valufi_dev`, then add Goose migrations + `sqlc` config and `.github/workflows/server-ci.yml`.
- 2026-12-20 — P0 Goose migrations, `sqlc` (`pgx/v5`), integration tests & `server-ci.yml`:
  - Installed pinned tools: `goose v3.30.2`, `sqlc v1.31.1`, `govulncheck v1.11.0`.
  - Added `server/sqlc.yaml` (`postgresql`, `pgx/v5`, `db/generated`), minimal reversible migration `server/db/migrations/20261220000100_baseline_service_metadata.sql` (no auth/PII/finance tables), queries `server/db/queries/service_metadata.sql`, generated code under `server/db/generated/`.
  - Added reproducible helpers `server/scripts/db.ps1` and `server/scripts/db.sh` (`validate`, `up`, `down`, `down-to-zero`, `status`, `roundtrip`, `sqlc`).
  - Added disposable-DB integration test `server/tests/postgres_integration_test.go` (`//go:build integration`, uses `TEST_DATABASE_URL`).
  - Added `.github/workflows/server-ci.yml` with `go-version-file: server/go.mod`, Go cache, `postgres:18-alpine` disposable service, pinned tool installs, `gofmt`, `go vet`, Goose validate/up/status/down-to 0/up, `sqlc` drift check, `go test -race` (unit + integration), build, and `govulncheck`.
  - Verified locally: `sqlc generate`, `gofmt -l .` (clean), `go vet ./...` (exit 0), unit tests `PASS`, `go build -o bin/api.exe ./cmd/api` (exit 0), `goose validate` (exit 0). Disposable DB roundtrip (`valufi_ci_tmp_56137`): `up` -> `status` -> `down-to 0` -> `up` all `OK`, `TestPostgresIntegration_ReadinessAndSQLCBaseline` `PASS (0.07s)`, disposable DB dropped cleanly.
  - Findings/limitations: `govulncheck ./...` exited `1` with 6 reachable vulnerabilities in 2 transitive modules (`golang.org/x/net@v0.51.0` -> fixed in `v0.64.0`: `GO-2026-7052`, `GO-2026-6617`, `GO-2026-6612`, `GO-2026-6611`, `GO-2026-6603`; `github.com/quic-go/quic-go@v0.59.0` -> fixed in `v0.59.1`: `GO-2026-5676`). `go test -race` not run on Windows (enabled on Linux CI runner). GitHub Actions workflow not yet executed remotely (no commit/push performed).
- 2026-12-20 — P0.02 dependency security remediation & CI hardening (`server/`):
  - Remediated all 6 `govulncheck` findings via targeted upgrades (`go mod tidy`, `go mod verify` -> `all modules verified`): `golang.org/x/net` `v0.51.0 -> v0.64.0`, `github.com/quic-go/quic-go` `v0.59.0 -> v0.59.1`, plus MVS-required minimums `golang.org/x/crypto` `v0.48.0 -> v0.60.0`, `golang.org/x/sync` `v0.22.0 -> v0.25.0`, `golang.org/x/sys` `v0.41.0 -> v0.50.0`, `golang.org/x/text` `v0.41.0 -> v0.44.0`.
  - Hardened `.github/workflows/server-ci.yml`: added `persist-credentials: false` on `actions/checkout@v4` and untracked-file check (`git status --porcelain -- db/generated`) for `sqlc` consistency.
  - Verified: `sqlc generate`, `gofmt -l .` (clean), `go vet ./...` (exit 0), unit tests `PASS`, `go build -o bin/api.exe ./cmd/api` (exit 0), `govulncheck ./...` (`No vulnerabilities found.`, exit 0), and disposable DB (`valufi_ci_tmp_51771`) roundtrip (`validate` -> `up` -> `status` -> `down-to 0` -> `up`) + `TestPostgresIntegration_ReadinessAndSQLCBaseline` (`PASS 0.17s`), DB dropped cleanly.
- 2026-12-20 — P0.02 remote CI verification (`server-ci.yml`):
  - Committed and pushed as `11309a7da66dd3f8e3fafb46e9c4eaeb36302b90` (`11309a7`) on `main`.
  - GitHub Actions **Server CI** run `50655108171` (https://github.com/toshak10243/Vaule_Fi/actions/runs/50655108171) completed with `success` across all steps (`postgres:18-alpine`, `gofmt`, `go vet`, Goose roundtrip, `sqlc` consistency, `go test -race` unit + integration, build, `govulncheck`).
  - P0.02 marked remotely verified. Next mandatory task: **P0.03** (Flutter `mobile/` foundation, Brand Kit assets, light/dark theme, routing, splash, tests, and `mobile-ci.yml`).
- 2026-12-20 — P0.03 Flutter foundation & `server-ci.yml` Node 24 update (branch `feat/mobile-foundation`):
  - Updated `.github/workflows/server-ci.yml` from `actions/checkout@v4` / `actions/setup-go@v5` to `actions/checkout@v7` (`v7.0.1`, `node24`) / `actions/setup-go@v7` (`v7.1.0`, `node24`) to resolve Node.js 20 deprecation warnings.
  - Created `mobile/` (`flutter create --org com.valufi --project-name valufi_app --platforms android,ios`), added `flutter_riverpod 3.3.2`, `go_router 17.5.0`, and `flutter_svg 2.3.0` only.
  - Extracted Brand Kit assets from `Branding/ValuFi_Brand_Kit.zip`: `07_Flutter/assets/branding/` → `mobile/assets/branding/`, `06_Splash/` symbol PNGs → `mobile/assets/branding/native/`, `04_Android/mipmap-*` → `mobile/android/app/src/main/res/`, `05_iOS/AppIcon.appiconset/` → `mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset/`. Updated `AndroidManifest.xml` label to `ValuFi`.
  - Implemented feature-first `mobile/lib/`: `app/theme/` (`ValuFiColors`, `ValuFiSemanticColors`, `ValuFiTheme`, `themeModeProvider`), `app/router/app_router.dart`, `core/config/app_info.dart`, `core/widgets/valufi_logo.dart`, `features/boot/presentation/boot_screen.dart` (reduced-motion aware), `features/shell/presentation/foundation_home_screen.dart` (no fake balances/dead CTAs), and `main.dart`.
  - Tightened `mobile/analysis_options.yaml`, added `mobile/test/widget_test.dart`, and created independent `.github/workflows/mobile-ci.yml` (`actions/checkout@v7`, `actions/setup-java@v5`, `subosito/flutter-action@v2` pinned to `3.38.5`, format/analyze/test/`flutter build apk --debug`).
  - Verified locally: Flutter `3.38.5` / Dart `3.10.4`, `dart format --output=none --set-exit-if-changed lib test` (`0 changed`), `flutter analyze` (`No issues found!`), `flutter test` (`All tests passed!`, 2/2), `flutter build apk --debug` (`app-debug.apk` built in 94.2s), installed and launched cleanly on physical Android device `10BE5D0AF80007U` with zero `AndroidRuntime`/`flutter` crash logs.
  - Pending: manual visual inspection of adaptive launcher icon clipping and light/dark splash on device, iOS icon/Xcode verification, Manrope font bundling, native splash plugin integration, PR merge approval, and remote CI verification. Next recommended task: merge PR after CI passes, then start **P0.04** (encrypted SQLCipher/key-wrapping spike).
- 2026-12-20 — P0.03 merged (PR #1, commit `31b75a5`):
  - Fixed Mobile CI Maven Central HTTP `429` failure (`8fc69fc`) by adding Gradle caching and bounded retry/backoff in `.github/workflows/mobile-ci.yml`.
  - Both PR #1 checks passed: **Mobile CI** (`50659068171`) and **Server CI** (`50659068092`). Merged to `main` (`31b75a5`). Outstanding manual visual QA noted for adaptive icon clipping and light/dark splash on device + unused template iOS icon cleanup.
- 2026-12-20 — P0.04 encrypted local storage spike (branch `feat/encrypted-local-storage`):
  - Dependency finding: `sqlcipher_flutter_libs` is officially EOL (`0.7.0+eol`). Selected maintained replacement: `drift 2.36.0` + `sqlite3 3.5.2` with `hooks: user_defines: sqlite3: source: sqlite3mc` (SQLite3MultipleCiphers, SQLCipher-compatible) + `flutter_secure_storage 11.2.0` + `path_provider 2.1.6` + `path 1.9.1`.
  - Added `mobile/lib/core/storage/`: `encrypted_storage_errors.dart`, `secure_key_store.dart` (Android `resetOnError: false`, iOS `first_unlock_this_device`), `database_key_manager.dart` (CSPRNG 256-bit hex DEK, fail-closed if DB exists with missing key), `encrypted_probe_database.dart` (fail-closed cipher check, canary header decryption check, never deletes/overwrites on failed unlock).
  - Hardened Android backup exclusions in `AndroidManifest.xml` (`allowBackup="false"`, `fullBackupContent="false"`, `data_extraction_rules.xml`).
  - Device-bound key note for P5: because Keystore/Keychain keys are non-portable across devices, future encrypted Drive/portable backups must wrap snapshots with an independent user-held recovery secret rather than the device DEK.
  - Added `mobile/test/encrypted_storage_test.dart`, `mobile/test/encrypted_probe_sqlite_test.dart`, and `mobile/integration_test/encrypted_storage_integration_test.dart`.
  - Verified locally: `dart format --output=none --set-exit-if-changed lib test integration_test` (`0 changed`), `flutter analyze` (`No issues found!`), `flutter test` (`9/9` passed including native `sqlite3mc` ciphertext-at-rest, unencrypted read failure, wrong-key/missing-key fail-closed, and intact recovery checks), `flutter build apk --debug` (`app-debug.apk` built cleanly).
  - Unverified/limitations: physical Android device `10BE5D0AF80007U` was disconnected during P0.04, so `integration_test/encrypted_storage_integration_test.dart` (real Android Keystore persistence) has not executed on-device yet; iOS Keychain/build requires macOS/Xcode runner. Next recommended task: reconnect Android device to run the integration test, approve/merge P0.04 PR, then start **P0.05** (`Money`/`Clock`/pure tests).
- 2026-12-20 — P0.04 SQLCipher upgrade & physical Android verification (`feat/encrypted-local-storage`):
  - Audit caught that `sqlite3mc` defaults to `sqleet` (ChaCha20-Poly1305) rather than SQLCipher AES-256-CBC. Inspected installed `sqlite3 3.5.2` build hook (`lib/src/hook/assets.dart`) and confirmed native upstream `source: sqlcipher` is built-in with SHA-256-verified binaries for Android, iOS, Linux, macOS, and Windows.
  - Switched `mobile/pubspec.yaml` to `hooks: user_defines: sqlite3: source: sqlcipher` and removed the `PRAGMA cipher` fallback in `encrypted_probe_database.dart` (now requires genuine `PRAGMA cipher_version;`).
  - Verified exact runtime cipher on host (`RUNTIME_CIPHER_VERSION=4.18.0 community`, `hmac check failed for pgno=1` on wrong key, `9/9` passed, `flutter analyze` clean, `dart format` clean).
  - Verified on physical Android device **`10BE5D0AF80007U` (`I2302`)**: `flutter test integration_test/encrypted_storage_integration_test.dart -d 10BE5D0AF80007U` built `app-debug.apk`, installed, printed `DEVICE_CIPHER_VERSION=4.18.0 community`, verified Android Keystore persistence, ciphertext at rest, wrong-key/missing-key fail-closed without modifying DB, and intact recovery (`All tests passed!`).
  - Verified genuine **two-process OS restart** on physical Android device **`10BE5D0AF80007U` (`I2302`)**: `encrypted_storage_restart_test.dart` built/installed via `adb install -r` (no uninstall/clear data). Process 1 (`PID 8723`) wrote encrypted synthetic DB (`RESTART_PHASE_WRITE=OK cipher=4.18.0 community`), terminated with `am force-stop`, Process 2 (`PID 9561`, `LaunchState: COLD`) reloaded Keystore key and decrypted marker (`RESTART_PHASE_VERIFY=OK cipher=4.18.0 community`), then removed synthetic test artifacts (`RESTART_CLEANUP=OK`).
  - Licensing noted: `drift` MIT, `sqlite3` MIT, `SQLCipher 4.18.0 community` BSD-style (include attribution in P8 legal notices), `flutter_secure_storage`/`path_provider`/`path` BSD-3-Clause.
  - Unverified: iOS Keychain (`first_unlock_this_device`) and iOS SQLCipher dylib execution remain pending until a macOS/Xcode environment is available. Next recommended step: open/merge PR #2 after Mobile CI passes, then start **P0.05** (`Money`/`Clock`/pure balanced-ledger tests).
- 2026-12-20 — P0.04 merged (PR #2, commit `73415d1`):
  - PR #2 **Mobile CI** (`50663113618`) completed `success`. Merged to `main` (`73415d1`); iOS Keychain/SQLCipher verification remains pending macOS/Xcode.
- 2026-12-21 — P0.05 Finance Domain Engine + P0.06 Admin Web & DevOps Foundation (branch `feat/p0-domain-admin-foundation`):
  - **Module A (P0.05):** Added pure Dart finance engine under `mobile/lib/core/finance/` (`finance_errors.dart`, `currency.dart`, `money.dart` with `BigInt` checked arithmetic & `RoundingMode`, `clock.dart` with `SystemClock`/`FixedClock`/`LocalDate`/`DateRange` `[start, end)`, `ledger.dart` with `AccountClass`, `LedgerAccount`, `LedgerPosting`, `JournalTransaction`, `LedgerFactory`, `LedgerSummaryCalculator`). Zero Flutter/network/DB/plugin imports. Added `mobile/test/finance_domain_test.dart` (incl. 100-tx property-style balance invariant). Verified: `dart format` clean (`24 files`), `flutter analyze` (`No issues found!`), `flutter test` (`20/20 passed`), `flutter build apk --debug` (`app-debug.apk`).
  - **Module B (P0.06):** Added `admin-web/` (Next.js `16.5.3`, React `19.3.1`, Tailwind CSS `4.3.5`, TypeScript `5.9`, ESLint `9`, Prettier `3.10`, Vitest `5.1.2` upgraded to clear 3 devDep advisories → `0 vulnerabilities`), Brand Kit `09_Web_Admin/` assets, accessible light/dark shell with reduced-motion & zero mock metrics/finance scope, `admin-web/.env.example`, and `.github/workflows/admin-ci.yml` (`checkout@v7`, `setup-node@v7`, Node 24, `npm ci`, format/lint/typecheck/test/build). Set `turbopack.root: process.cwd()` in `admin-web/next.config.ts` and expanded `mobile-ci.yml` `dart format` to include `integration_test`.
  - **Revised plan:** Docker and Docker Compose are no longer required; removed uncommitted Docker-specific files (`infra/docker-compose.dev.yml`, `infra/.env.example`, `server/Dockerfile.dev`) and updated docs for native local development (Go, PostgreSQL, Flutter, Next.js) and future direct VPS deployment while keeping all three GitHub Actions workflows (including disposable PostgreSQL CI service in `server-ci.yml`).
  - Existing Go server verified unaffected: `go vet ./...`, `go test ./...` (`PASS`).
  - Next recommended step: open PR #3 for `feat/p0-domain-admin-foundation`, verify `admin-ci.yml`/`mobile-ci.yml`/`server-ci.yml` remotely, then begin **P1**.
- 2026-12-21 — P0 complete (PR #3 merged, `main` @ `1f3241e`):
  - **Admin Web CI** (`50665417482`) and **Mobile CI** (`50665417258`) passed on PR #3. Merged to `main` (`1f3241e`). Outstanding platform QA preserved: P0.03 manual device icon/splash check and P0.04 iOS Keychain/SQLCipher verification (macOS/Xcode).
- 2026-12-21 — P1 Module A: Identity DB & Registration Foundation (branch `feat/identity-registration`):
  - Added passwordless Goose migration `server/db/migrations/20261221000100_create_users_identity.sql` (`users` table with UUID PK, `email_normalized` UNIQUE, CHECK constraints incl. `active` requires `email_verified_at IS NOT NULL`, indexes on `status` and `created_at`; no password/PIN/finance/PII profile columns).
  - Added `server/db/queries/users.sql`, regenerated `server/db/generated/` (`sqlc v1.31.1`).
  - Added `server/internal/users/`: `model.go`, `normalize.go` (no dot/plus stripping, RFC `net/mail`, CSPRNG UUIDv4), `repository.go` (`sqlc`/`pgx/v5`), `service.go` (`RegisterPending` non-activating & race-safe, `ActivatePending` not yet exposed via HTTP).
  - Added `*.tsbuildinfo` to root `.gitignore` (minor hygiene from PR #3).
  - Added unit tests `server/internal/users/service_test.go` and disposable-DB integration tests `server/tests/users_integration_test.go`.
  - Verified: `go mod verify`, `sqlc generate`, `gofmt -l .` (clean), `go vet ./...`, unit tests (`config`, `logging`, `server`, `users` `PASS`), `go build -o bin/api.exe ./cmd/api`, disposable DB roundtrip (`up` → `status` → `down-to 0` → `up` for `20261220000100` + `20261221000100`), integration tests (`PASS 0.597s`, DB dropped cleanly), `govulncheck ./...` (`No vulnerabilities found.`).
  - Pending approval: commit/push Module A on `feat/identity-registration` (PR #4) so **Module B** (`feat/email-otp-verification`) can cleanly branch from verified Module A without mixing uncommitted work.
- 2026-12-21 — P1 Module B: Secure Email OTP & Registration Verification (branch `feat/email-otp-verification`, based on `5552e6b`):
  - Module A pushed to `origin/feat/identity-registration` (`5552e6b`) for PR #4.
  - Added Goose migration `server/db/migrations/20261221000200_create_verification_challenges.sql` (no plaintext OTPs; 64-char HMAC-SHA256 digest, `attempts`/`max_attempts`, `resend_after`, `consumed_at`, `revoked_at`, `request_ip`, FK to `users`, CHECK constraints & indexes).
  - Added `server/db/queries/verification_challenges.sql` (`FOR UPDATE`, atomic consume, persistent attempt increment, cooldown/rate counts) and regenerated `server/db/generated/`.
  - Added `internal/otp` (`crypto/rand` + `math/big` unbiased numeric OTP, domain-separated HMAC-SHA256 bound to `challenge_id|purpose|email|otp`, constant-time `hmac.Equal`), `internal/email` (`Sender` interface, responsive ValuFi HTML/text template, in-memory `FakeSender`), and `internal/auth` (`SignupService`, transactional `PostgresStore`, Gin API v1 handlers `/api/v1/auth/signup/start`, `/email/resend`, `/email/verify` with 16 KiB body limit & zero tokens returned).
  - Updated `internal/config`, `server/.env.example`, `internal/server/router.go`, and `cmd/api/main.go`. Production/staging configs reject `EMAIL_PROVIDER=fake` and weak `<32`-byte `OTP_HMAC_SECRET`.
  - Verified: `gofmt -l .` (clean), `go mod verify`, `sqlc generate`, `go vet ./...`, unit tests (`config`, `email`, `otp`, `logging`, `server`, `users` `PASS`), `go build -o bin/api.exe ./cmd/api`, disposable DB roundtrip (all 3 migrations), integration tests (`PASS 1.164s`, DB dropped), `govulncheck ./...` (`No vulnerabilities found.`).
  - Added `internal/email/smtp.go` (`EMAIL_PROVIDER=smtp`): mandatory `STARTTLS` (port 587) or implicit TLS (port 465), TLS 1.2+ with full certificate verification, no plaintext fallback, `smtp.PlainAuth`, CRLF header-injection rejection, context deadlines, sanitized `ErrDeliveryFailed`, reusing responsive ValuFi HTML/text templates in `multipart/alternative` MIME. Wired in `cmd/api/main.go`, `internal/config/config.go`, and placeholder-only `server/.env.example`.
  - Verified: `gofmt -l .` (clean), `go vet ./...`, unit tests (`config`, `email` incl. STARTTLS-refusal test, `otp`, `users`, `server` all `PASS`), `go build -o bin/api.exe ./cmd/api`, `govulncheck ./...` (`No vulnerabilities found.`).
  - Live email NOT sent (user configures local `server/.env` directly and approves recipient before any live send). Next recommended step: approve syncing `feat/email-otp-verification` onto merged `main`, committing, pushing, and opening **PR #5**.

## 7. Decisions, assumptions and open owner approvals [R-07]

| Decision | Baseline | State |
|---|---|---|
| Product name/tagline | ValuFi / Value Your Money | selected in conversation; clearance pending |
| Backend | Go/Gin + PostgreSQL, hosted on Hostinger | selected; no NestJS/Supabase |
| Financial persistence | encrypted local ledger; user-controlled Drive | selected direction |
| Public signup/referral | minimal fields and optional code | selected direction |
| Admin | Next.js metadata only | proposed based on prior discussion; owner may refine |
| App platform | Android-first, iOS-ready | proposal |
| Identity | email verification, passkey/stronger sign-in before production; local 6-digit PIN | proposal; confirm exact UX/provider/recovery |
| Card privacy | last4 only, no full card PAN/CVV/financial secrets | safety baseline |
| Backup | independent recovery key, retain prior backups, optional portable | proposal; confirm UX/default retention |
| Reports | on-device; first email composer; optional direct delivery after review | proposal; confirm provider, user consent and retention |
| Profile score | weighted optional personalization; security separate | proposal |
| Currency/time | INR, Monday week, FY Apr–Mar, timezone user configurable | proposal |
| Scheduling | best-effort, no locked vault bypass | safety baseline |
| Advanced / AI | phase gated, local deterministic queries, explicit opt-in cloud | proposal |
| Brand | existing geometric V, deep emerald/mint, Manrope | based on delivered Brand Kit |
| Infrastructure | Docker Compose, Nginx, private PG, initial VPS estimate, no Redis mandatory | proposal |
| Product release | public after security/device/legal/store testing, no bank certification claims | gate |

**Open decisions before implementation/release:** supported OS versions/device minimum; stronger sign-in/passkey and account recovery flow; email provider/domain/OTP cost; OAuth credentials and consent screen; actual VPS plan/domain/subdomains/backup provider; admin owner/MFA roles; legal/privacy/terms and account retention; India launch markets and regulatory classification; optional premium/referral reward policy; languages/FX; AI provider/privacy/opt-in and cost; independent security review. Do not block safe P0 scaffolding on deferred choices. No domain/trademark availability verification done. Record owner approval here with date, affected IDs and reason; do not silently modify architecture assumptions.

## 8. Cross-phase release checklist [R-08]

- [ ] Actual core flows run offline after enrollment; all financial data encrypted and no remote finance endpoint.
- [ ] Journal test matrix and migrations verified; dashboard/export/receivable values match; no duplicate transfer expense.
- [ ] Account identity, referral, passkey/strong auth, local PIN/key binding, failed attempt and offline lifecycle verified.
- [ ] Backup restore round-trip on new device, wrong-key and rollback test, risk communication and recovery instructions.
- [ ] PDF/CSV real outputs open/read; email consent, failure/metadata/retention confirmed; schedule limitations explicit.
- [ ] Responsive mobile layout/animations/accessibility, native splash/icon assets, no dummy production screens, theme consistency.
- [ ] Auth/RBAC/token/OTP abuse, data boundary, logs and dependencies reviewed, security findings fixed; admin MFA verified.
- [ ] Hostinger staging/prod TLS/private PG, encrypted server metadata backup and restore drill, monitoring and tested rollback.
- [ ] Privacy/legal/consent/delete/store disclosures, source/licensing, brand name/mark clearance, terms and support ready.
- [ ] AI optional feature remains off unless validation and approved data handling; no unsupported security/investment claims.
- [ ] Owner signs off evidence with limitations and release scope; actual runtime not claimed until tested.
