# ValuFi — Product Requirements & Business Rules

**Document ID:** VF-PRD | **Revision:** 1.0 | **Status:** approved direction / implementation proposal | **Owner:** Toshak Sharma, Tristara IT Solutions

> Read this document for WHAT to build and WHY. For technical decisions see [Architecture](02_ARCHITECTURE_SECURITY.md); for screens and motion see [UI](03_MOBILE_UI_UX.md); for phase order, acceptance gates and AI-agent workflow see [Roadmap](04_ROADMAP_AGENT_PLAYBOOK.md). These four documents are planning specifications, not evidence that features are already implemented.

## 1. Product identity and vision [P-01]

- **Name:** ValuFi (Value + Finance).
- **Tagline:** Value Your Money.
- **Purpose:** an offline-first, privacy-focused personal finance operating system and financial record vault for individuals. Start in India (INR), designed for expansion. Users should understand where money comes from, where it goes, what is pending, what is saved, and whether targets are on track.
- **Audience:** salaried people, students, freelancers, software engineers, consultants, small-business owners and anyone tracking personal finances. The initial founder user is Toshak Sharma, but the product must support independently registered public users.
- **Brand:** deep emerald and mint, geometric V/upward growth arrow; use the already delivered ValuFi Brand Kit. Do not invent a different logo.
- **Goals:** quick daily recording (ideally under 10 seconds after setup), trustworthy calculations, beautiful insights, easy backup/restore, intuitive controls, configurable experience, and clear privacy.
- **Non-goals:** ValuFi is not a bank, wallet that holds funds, UPI/payment processor, investment advisor, lending service or accounting/tax certification product. No real money movement, automated bank scraping, storing financial credentials, promises of bank-grade certification, or unconsented financial data collection. Balances are user-maintained unless a future authorized integration is separately approved.
- **Release strategy:** build working core before optional features; roadmap phase IDs establish scope. No fake integrations shown as real.

## 2. Fixed product decisions [P-02]

| Decision | Requirement |
|---|---|
| Mobile | Flutter, Android first; iOS-compatible design from the start |
| API | Go + Gin, modular monolith |
| Server data | PostgreSQL on Hostinger VPS for identity, referral, configuration, support, security and admin operations only |
| Financial data | Per-user encrypted local SQLite ledger + encrypted attachments; no Supabase, no cloud finance database |
| Backup | User-controlled encrypted Google Drive backup; verified recovery key; manual export as alternate recovery path |
| Authentication | Minimal account creation, email verification, local 6-digit PIN, optional biometrics, session/device management |
| Admin | Separate Next.js web app; cannot browse the user's ledger, bank accounts, balances, or receipts |
| Reporting | On-device daily/weekly/monthly/yearly/custom statements, PDF/CSV and explicit email delivery |
| AI | Future opt-in assistant; no automatic remote sharing of records; local deterministic calculations are source of truth |
| Design | Premium, responsive, accessible light/dark UI and purposeful motion |

**Terminology:** "account" can mean ValuFi identity or financial account. Label these separately in UI and code. "Profile" means identity/personalization data, not financial account. "Wallet" is a record of cash or another balance; it is not actual stored value.

## 3. Personas, jobs and main journeys [P-03]

| Persona | Job | Critical journey |
|---|---|---|
| Regular user | Record money daily, know remaining cash | PIN unlock → quick add expense → choose cash/account → save → dashboard |
| Freelancer/engineer | Manage salary, project income and outstanding client payments | Create project/receivable → record partial payment → due reminder → client report |
| Goal planner | Set a monthly earning/saving target | Set target → view progress and remaining → compare months |
| Privacy-conscious user | Keep bank/account information and receipts without cloud exposure | Create local account → mask details → re-authenticate to reveal → encrypted backup |
| Returning/new-device user | Recover private financial history | Verify account identity → connect Drive → enter backup recovery secret → verify/preview restore |
| Admin/operator | Manage registrations, app versions, referrals and support | Separate admin login → role-limited change → audit log; no ledger access |

## 4. Feature catalogue and release priorities [P-04]

Phase mapping is authoritative in [Roadmap](04_ROADMAP_AGENT_PLAYBOOK.md). Priority Tier 0 = essential foundations; Tier 1 = complete finance/reports; Tier 2 = advanced; Tier 3 = experimental/future. Tiers are feature priorities, not the P0–P8 implementation phase IDs. IDs are stable and referenced by tests.

### F01 — onboarding, identity, sessions (Priority Tier 0)
- Welcome/tutorial (skip), local language/default currency selection, privacy explanation.
- Minimal sign-up: full name, email address, optional referral code, required terms/privacy consent. No forced phone, DOB, profession, address, PAN, Aadhaar or bank data.
- Send verification code, enter code, resend cooldown, edit incorrect email, retry/error/rate-limit state; verify ownership then secure device enrollment. Stronger authentication/passkey pathway per technical security specification. Google sign-in optional after correct OAuth setup; not a substitute for local PIN. Avoid custom passwords unless a later decision requires them.
- Create and confirm 6-digit app PIN, reject trivial patterns, optional biometric setup, explain recovery. Local first-run security onboarding; tutorial can be dismissed, PIN cannot be skipped for private data.
- Existing user sign-in, account verification, offline returning-user unlock, device/session list, revoke device, change PIN, forgot PIN (identity verification + local recovery constraints), lock on foreground/background/timeout, failed attempts and security notices.
- Logout with explicit local-data retention or secure removal choice; no deleting data silently. Switch identities only after closing DB, clearing memory/session UI and verifying ownership; one active local vault per user/device. Account deletion (server + explicit device/backup handling; no false remote wipe promise).
- Optional future guest mode: local encrypted guest vault, explicit link/migration to verified account; do not silently merge guest data.

### F02 — profile, preferences and completion (Priority Tier 0)
- Profile name, avatar, verified email, optional mobile number (verification required before trusted use), profession, optional DOB (not requested by default), preferred currency, timezone, language, period preference.
- Settings: theme system/light/dark/AMOLED option, date/time and amount format, fiscal year/week start, notification preferences, dashboard order, app lock timeout, privacy mode, backup preference, legal versions, support links.
- Profile completion is a configurable indicator of personalization, NOT security rating or eligibility. Proposed weights: name 20, verified email 20, currency 10, timezone 10, profession 10, avatar 10, reporting-period preference 10, first earning/savings goal 10 = 100. Recalculate from actual valid/explicitly confirmed fields (default-only preferences do not count until confirmed); never ask for DOB/phone just to inflate score. Allow dismiss/skip optional tasks; setup checklist is separate from security readiness.
- Show security readiness separately: PIN enabled, biometrics optional, recovery configured, backup last successful; avoid equating profile completion with "secure."
- Referral: generate unique public code on successful registration (e.g. TOSH4821); optional invite code at signup, normalize case/trim, validate and let user skip; share link or code/copy, invited/joined counts only where evidenced, explain reward rules if enabled. No fake pending invitations; no contact scraping. No referral rewards in first release. Anti-self-referral, no repeat referral relationship, rate limit and abuse review.

### F03 — dashboard and home (Priority Tier 0/Tier 1)
- Balances: total liquid assets (bank + cash + wallet), total liabilities, optional net worth, today/current period income, expenses, net savings, available cash, pending receivables, payable amount, earning/saving target progress/remaining.
- Personalize dashboard card visibility/order, selected currency/profile and period presets; quick actions add income/expense/transfer, scan receipt, add pending payment, generate statement. Quick entry also available via bottom action/shortcut.
- Trends: income vs expense, monthly saving line, category distribution, account split, top sources/payers, largest expense, highest earning month/day, daily average and period comparison. Tap charts to drill down to exact filtered records. Respect hide-balance toggle across cards, charts, recent activity, widgets and notification privacy.
- Recent transactions, upcoming due payments/EMIs/subscriptions, goal progress, pending receivable aging and backup/security reminders (non-intrusive). Empty dashboard with meaningful next actions, not dummy financial values. Use seeded demo ONLY in explicit demo mode.

### F04 — income, expenses, categories, transactions (Priority Tier 0)
- Support recorded income, expense, internal transfer, opening balance, account adjustment, refund/reversal, card purchase and repayment. Date/time may be backdated; future expected payment is a planned/receivable record, not cash posted until confirmed.
- Required entry fields: transaction type, positive amount, effective date, account (source/destination for transfer); relevant category for income/expense. Optional: payer/payee, client/project, status, payment method, transaction/UTR reference, remarks, tags, attachment(s), tax/fee split if explicitly enabled. Defaults: today, last used account and currency; quick entry and advanced expansion.
- Income categories salary, freelance, business, bonus, interest, gifts, other; expense categories bills, food, housing, shopping, travel, health, education, software, taxes, subscriptions, other. Seed defaults, allow create/rename/icon/color/archive/subcategory/custom sorting. Never remove historical references on archive.
- Custom payment methods (UPI, cash, NEFT, IMPS, card, cheque, etc.) are labels; no real payment execution. Store normalized amount and reference, not credentials.
- Search by title/name, masked reference, remark, tag, account, range, amount, project, status/category/type; sort, group by date, calendar view, multi-filter, pagination/virtual list. Add/edit/duplicate, archive or trash with undo, confirmed delete; immutable ledger correction/reversal under the hood. Preserve audit dates and history locally.
- Split expense among categories; later split among projects/tags without duplicating money. Recurring template for salary, rent, subscription or other. Generate occurrence once per due period (unique recurrence key) and optionally confirm rather than auto-post; keep skipped/paused state. Handle month end, missed occurrences and DST.

### F05 — financial accounts, cash, digital vault and cards (Priority Tier 0/Tier 1)
- Multiple bank accounts and cash wallets, custom account name, bank, account type, currency, opening balance/date, holder name, optional account number, routing/IFSC, branch, remarks, account icon/color, status. Validate plausible length/format without claiming bank validation; do not require sensitive details to create an account.
- Bank account number defaults masked (last four only); optional full **bank account** number stored encrypted in local vault and only revealed after fresh PIN/biometric re-authentication. Reveal expires quickly and remasks when navigating/backgrounding. No full bank detail in notifications/logs/exports by default.
- Cash wallet treated as asset; cash received, cash expense, ATM withdrawal, cash deposit and balance reconciliation. Withdraw/deposit and inter-bank movement are transfers, not income/expense; record bank fee separately.
- Cards: debit card links to asset account and is a payment label; credit card has liability account. Card nickname, issuer, network, last four digits, optional expiry month/year, linked account, credit limit, statement/due dates, annual fee, rewards points and notes. Track statement balance, outstanding, repayments, due/overdue, utilization (only for positive credit limit).
- **Never store full card PAN, CVV/CVC, magnetic stripe data, ATM PIN, UPI PIN, bank login/password, recovery codes for other services, OTPs or credential screenshots.** Last-four-only display is intentionally safer. Attachments are not a loophole: warn and provide redaction guidance before importing financial documents.
- Balance edits use reconciliation adjustments with date/reason, never overwrite actual derived balance. Archive inactive accounts; if balance non-zero provide transfer/reconcile before archive, retain past transactions. No automatic external balance verification.
- User-facing "Vault" for masked account details and private documents, optionally locked with separate re-auth; receipts tagged to transactions; general document metadata only when necessary, no passwords or secret storage.

### F06 — receivables, clients, projects, payables and invoices (Priority Tier 1/Tier 2)
- Client/person directory: name, optional contact, business, projects, remarks (local only); no automatic upload/sync of contacts.
- Projects: client, title, description, start/end, estimate, agreed total, milestone schedule, stage. Receivable: payer/project, billed amount, date due, status, payments, memo/ref, attachments.
- States: DRAFT → OPEN → PARTIAL → PAID; OVERDUE is derived from open balance and local due date; CANCELLED for invalid/outstanding item. Cancel remainder explicitly; never erase settled payment history. Actual received income linked to payment record; partial receipt increases actual income once. Planned income stays out of earned/cash totals. Handle duplicates/overpayment with explicit credit or separate income; never negative due by default.
- Payables / udhaar: owed to and owed by, principal, due date, installments, reminders, settled amount; classification distinguishes loans from income/expense. No lending service.
- Invoice: local numbered invoice with value/date/bill-to/milestones/discount/tax fields and receipt link; PDF generation and explicit share/WhatsApp/payment reminder. Do not claim GST compliance; tax invoices require separate review. Reminder messages are user-confirmed, no automatic spam.
- Client/project analytics: actual receipts vs invoices, outstanding, payment aging, top payers by period, project profit if tagged expenses, export filtered reports.

### F07 — goals, budgets, savings and reminders (Priority Tier 1)
- Earning targets: monthly default; weekly, yearly, custom scope; target amount, effective start/end, income categories/accounts filter, label, carry/clone next period option. Set independent savings targets and multi-period goal history.
- Show actual eligible net income, target remaining, progress percentage, daily required pace (only with positive remaining days), achieved/overachieved, trend comparison; never treat pending invoices or transfers as earned. Optional future planned projection visually distinct.
- Budget by expense category/subcategory/overall, period, threshold and rollover policy; actual net expenses vs budget, remaining/over, alert thresholds, override/behaviors configurable; no transaction blocked due to budget.
- Savings goals: target amount, due date, description, earmarked account/virtual allocation, deposits/withdrawals as allocations, progress and milestones. Avoid double-counting allocations as extra cash or expenses.
- Reminders for due receivables, bills, subscription/EMI, targets, birthdays optional, backup and reports; local notification permissions, snooze/reschedule, quiet hours, privacy-friendly notification text, timezone aware. No background job guarantee.

### F08 — reports, exports and attachments (Priority Tier 1)
- Dates: today/yesterday, daily, weekly (default Monday), monthly, quarterly, yearly, India financial year Apr–Mar, custom date, all time; user-configurable week/fiscal year/time zone. Compare previous comparable period.
- Daily/weekly/monthly/yearly statement with opening and closing balances, transaction rows (date, account/category, masked reference, credits/debits, running balance for account-wise statements), income, expenses, transfer totals separately, savings, target, pending/payment status, generated timestamp and applied filters. Statement is **user-maintained records, not official bank statement**.
- Filters: account/cash/cards, transaction type, category, tags, client/project, status, income or expense, pending, budget; include receipt references or optional receipt pages with consent. Export PDF, CSV, later XLSX (safe spreadsheet export, formula injection protection). CSV import preview, column mapping, duplicate detection, all-or-nothing or explicit partial import; PDF import/OCR later and never overwrite unreviewed values.
- Generate previews and PDF on-device. Results actions: Download PDF, Share, Get via email; password-protected PDF when supported by tested library or secure encrypted alternative; verify file size, local error handling, user-selected destination. Never silently export full bank details. Email defaults to verified own email; explicit recipient and attachment confirmation. See technical privacy rules before using server-based mail.
- Daily statement on tap always possible when unlocked; optional scheduled reminders and best-effort background report delivery only with explicit opt-in, OS constraints, secure key access and clear failure state. No sending a report when vault locked if unavailable; do not bypass lock for scheduling.
- Receipt attachment camera/gallery/file chooser, image/PDF preview, optional compression, multiple files, safe allowed formats/size, encryption, rename/link/unlink/delete, thumbnail protection and backup inclusion toggle/warning. OCR draft later. Request permissions just in time, no broad storage permission when picker available.

### F09 — backup, restore, privacy and support (Priority Tier 0/Tier 1)
- Google Drive connection via system OAuth, limited scope; backup now, scheduling preferences (manual/daily/weekly/monthly, Wi-Fi only, charging optional), status with actual timestamp, snapshot size/count/version, retained versions, available storage/failure/retry, receipts inclusion choice, disconnect/delete backups with confirmation.
- Vault and attachments encrypted before upload; versioned snapshots, user-held recovery secret, integrity checks, no server keys. Offer portable encrypted backup file and recovery rehearsal. New-phone restore verifies identity and backup ownership, asks for secret, previews dates/counts, validates compatibility and allows explicit replacement; keep pre-restore backup and avoid merging implicitly. Never promise recovery without the secret. No live multi-device sync initially.
- User can export/deactivate/delete account, delete local vault, delete authorized Drive backup (if authorized), revoke sessions or disconnect Drive independently; explain where copies remain (email/download/Drive). Data/privacy screen with clear scopes.
- Feedback, bug report, tickets/FAQ/contact, optional sanitized diagnostic bundle with preview and explicit consent; no financial logs. Legal notices and consents, app version, changelog, rate app. Push announcements optional and not sensitive.
- Recycle bin for reversible local deletion with retention/empty confirmation; permanently purge attachments safely, retain immutable correction trail where required for calculations. Explain historical statements change if corrected.

### F10 — admin/operator and public product services (Priority Tier 0/Tier 2)
- Secure separate Next.js admin: sign-in, MFA/passkeys, roles (owner/admin/support/read-only), registrations/verification status, active sessions summary (metadata only), account status, lock/unlock/revoke session, referral code stats/abuse flags, legal consent versions, app minimum/version messages, feature flags/maintenance mode, announcements, support tickets/replies, email delivery metadata/retry, account deletion handling and audit events.
- Aggregates: total registered, verified, active device count/last login, signups over time, referral conversions, support queue (no fabricated activity). No per-user finance totals, bank numbers, receipts, goals, or "impersonate vault" function.
- Config flags from server are allowlisted, cached and have safe offline defaults; no global flag can bypass local privacy/security. Maintenance or forced update cannot destroy data; offline vault access remains safe where possible.
- Optional premium entitlements/payment platform later: manage subscription metadata only, no custom card storage. Do not introduce reward payouts or monetization without separate legal/product decision.

### F11 — advanced finance (Priority Tier 2)
- Loans/EMI: lender, principal, rate/term, installment schedule, interest/principal breakdown, outstanding and due/done, reminders; amortization calculator informational, user-confirmed schedules. Loan draw = asset/liability, principal repayment not expense; interest/fees expense.
- Investments and assets: manual entries (FD, mutual funds, stocks, gold, vehicle, devices, etc.), acquisition price/date/quantity, valuation and as-of date, liabilities, net worth snapshots; no automatic trades or investment recommendation. Future verified market data optional, label delays/sources. Never assume investment gain equals cash income.
- Subscriptions: amount/cycle/next due/service, account, pause/cancel reminder; recurring entry integration; monthly equivalent shown as estimate.
- Tax and professional records: financial year receipts/expense categorization and export; not filing/calculation guarantee. Multiple local workspaces (personal/freelance/business) with clean scope and optional combined summary without double-counting. Multiple currencies/FX later: base and native amounts/date/rate/source, explicit conversion, no silently adding different currency units.
- Custom transaction fields, optional templates, transaction tags, OCR import, calendar, widgets/shortcuts with lock/privacy, local activity history, accessible Hindi/English localization, advanced custom report templates and dashboard personalization.
- Optional referral/premium features and anonymous opt-in analytics; no selling financial records.

### F12 — AI assistant & intelligent automation (Priority Tier 3)
- Start with deterministic insights without AI: top income sources, spending change, recurring expenses, missed target, budget threshold and rule-based anomaly flags.
- Future AI experiences: natural language Q&A ("iss month kitna kharcha hua?"), voice-to-draft transaction, receipt OCR/invoice extraction, category suggestions, duplicate/anomaly detection, smart search, readable monthly summary, savings/goal insights, receipt matching and optional trend projections. Ask before applying edits or creating transactions; preview sources/amount/date/account and confidence.
- Prefer on-device OCR / local models and structured, read-only aggregate tools for calculations. AI never gets account IDs/numbers/card data or raw local vault by default. Cloud AI optional independent consent per feature; preview/redact minimal selected payload, no raw DB/files by default, no unconsented training/retention claims. Explain providers and actual policies before enabling. Treat imported text/receipts as untrusted. No transaction execution, banking access, investment directives, guaranteed savings or autonomous payment actions.
- Failure modes: offline, provider timeout, uncertain extraction, unsupported language, incorrect inputs. Fall back to manual entry and deterministic reports; show uncertainty, user correction and local provenance. Backend only proxies approved opt-in AI calls; bounded usage and budget; no API secrets in app. Keep feature flag off until privacy/security review.

## 5. Core ledger and calculation contract [P-05]

**Accounting invariants** (implementation details in Architecture, A-05):
1. Each posted operation creates a balanced journal, entries sum to zero in its currency. Integer minor units (INR paise); no floating-point money. Drafts, invoices and reminders do not change balances.
2. Record effective local date/time and UTC audit timestamp. Opening balance is equity, not income. Edits/deletion create reversal/replacement; prevent double counts and preserve referential integrity.
3. Asset & expense accounts are debit-normal, liability & income & equity credit-normal. All displayed amounts are derived from journal entries, never client UI totals. Reports filter effective date, not creation time.
4. Receivable balance = agreed/invoiced amount − applied confirmed receipts − approved credits/cancelled amount. Outstanding = max(0, result); overdue if open and due date before today.
5. Actual income = net income-account credits in period after reversals. Net expenses = net expense-account debits after refunds. Net savings = actual income − net expenses. Saving rate = net savings / income × 100 when income > 0; otherwise show N/A. Do not imply savings as a separate cash account.
6. Monthly earning target = user amount; eligible earned amount according to explicit account/category filter; remaining = max(0, target − earned); progress = earned/target × 100 if target > 0, may exceed 100. Visual bar clamp 0–100; numeric display actual, if negative show clearly. Zero/unset target has no percent. Required daily pace = remaining/remaining eligible calendar days (include today if period active).
7. Liquid balance = bank + cash + selected eligible wallets; liabilities separately. Net worth = eligible assets − liabilities, manual valuation as-of date shown. Credit limits are not assets. Account balance computed from historical positions including openings/adjustments; no duplicate currency conversions.

| Example (INR) | Expected result |
|---|---|
| Open bank 20,000 | bank 20,000; income 0 |
| Receive salary 10,000 in bank | bank 30,000; income 10,000 |
| ATM withdraw 3,000 | bank 27,000; cash 3,000; liquid total 30,000; expense 0 |
| Pay cash 500 food | cash 2,500; expense 500; net savings 9,500 |
| Credit card shopping 1,000 | liability 1,000; expense total 1,500; bank unchanged |
| Repay card 1,000 from bank | bank 26,000; liability 0; expenses still 1,500 |
| Refund 200 of food to cash | cash 2,700; net expense 1,300; savings 8,700 |
| Invoice 15,000, receive 5,000 | outstanding 10,000; actual income increases 5,000 only |
| Target 25,000; total actual income 15,000 | target 60%; remaining 10,000 |

## 6. Nonfunctional requirements [P-06]

- Privacy by design, data minimization, explicit permissions and disclosure, local calculations, no financial data in crash analytics, no secrets in logs. See A-07.
- Correct offline flows after valid device enrollment: add/edit/read reports without network; registration/referral validation, server session changes, email provider and Drive need network; clearly communicate.
- Fast startup and smooth scrolling on representative mid-range Android devices (UI doc targets, not claims); pagination and indexed queries; app handles 100k records as test target. Money operations crash-safe and atomic.
- Accessibility: readable contrast, text scale 200% critical flows, TalkBack/VoiceOver, reduced motion, original labels even with icons, meaningful chart text alternatives; Hindi localization foundation, English default.
- Reliability: versioned migrations, encrypted restore validation, explicit failure state, recoverable operations, app crash/low storage handling, no untested destructive migrations. Export and retention controls.
- Supported OS versions, minimum device target, store/legal requirements and privacy documentation to verify before release; no guarantee of compliance or certification until reviewed.
- Notifications: user opted in, no balances in lock-screen content by default, no sensitive push payload. User can disable each reminder.
- Product success measurements: completed onboarding, successful local transaction, valid reconciliation, target tracking, self-reported statement/restore success, crash-free operation. Measure only opt-in non-financial telemetry; do not track private amounts.

## 7. Out-of-scope/deferred decisions [P-07]

- Live bank/AA/SMS integrations, automatic real-money payment/withdrawal, account aggregator, KYC/AML, tax filing, lending, payment cards, public social feeds, shared family vaults, cloud financial sync, multi-device merge, subscription monetization and referral rewards require separate designs/consent/legal review.
- Chosen defaults are proposals where not specified: Android-first, INR, Monday week start, FY Apr–Mar, passkeys as stronger auth, optional mobile/profession, last-four-only cards, encrypted backup recovery key. Owner can change with a recorded decision in roadmap; do not let coding agents assume approval for scope expansion.
- Public store name/trademark/domain, legal policies and regulatory scope must be verified by owner before publication.
