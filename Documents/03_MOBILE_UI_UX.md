# ValuFi — Premium Mobile Design System, Screens & Motion

**Document ID:** VF-UI | **Revision:** 1.0 | **Status:** design specification (no app implemented)

> Source of feature scope: [PRD](01_PRODUCT_REQUIREMENTS.md). Security and domain logic: [Architecture](02_ARCHITECTURE_SECURITY.md). Implementation gates: [Roadmap](04_ROADMAP_AGENT_PLAYBOOK.md). UX decisions here are proposed defaults; never copy an existing bank or proprietary app interface. Build a recognizably original ValuFi experience.

## 1. Design vision [U-01]

**ValuFi — Value Your Money.** Premium means clarity, precision, trust and polish, not excessive gradients, fake rewards, or complicated animation. The user should know what money is available, earned, spent, pending and saved within seconds. Design for repeated daily use and one-handed interaction.

- Deep emerald foundation, restrained mint accents, crisp neutral surfaces, typographic financial numbers, simple geometric motifs inspired by the V/upward arrow.
- No hardcoded user name, demo balances, charts, month or account names in production; realistic seeded data only in explicit debug/demo mode.
- Content first: one dominant financial figure, next actions and relevant trend. Avoid decorative badges, generic cards, dense explanatory copy and repeated headings.
- Use a native-quality Flutter app feel: responsive feedback, shared component library, semantic labels, platform date/file pickers, predictable back handling.
- Accessibility and speed beat visual effects. Dark theme is designed independently, not inverted; optional AMOLED black variant.
- Do not mimic a bank or payment app exactly; do not imply ValuFi holds money. Use "Your recorded balance" when first explaining totals.

## 2. Assets and brand usage [U-02]

Use the supplied **ValuFi Brand Kit** folder variants. Copy `07_Flutter/assets/branding/` to `mobile/assets/branding/`; declare assets in pubspec. Prefer outlined SVG via flutter_svg for in-app wordmark/symbol; PNG 1x/2x/3x fallback. Keep original proportions, clear space and color. Use `03_App_Icon/valufi_app_icon_master.png` and `04_Android/`, `05_iOS/AppIcon.appiconset`, `06_Splash/`, `08_Notifications/` variants for native platform setup; verify adaptive clipping and launch states on real devices. `09_Web_Admin/`, `10_PDF_Email/` and `11_Store_Social/` provide related assets. Copy design tokens from `12_Guidelines/` or implement matching theme constants. No runtime logo generation, stretching, recoloring or replacing with text.

- Native launcher: solid deep emerald icon; OS controls mask. Android themed icon separate mono. iOS marketing icon opaque. App splash: deep emerald/mint dark or white/forest light, center logo; OS native splash may restrict image/animation.
- Branded app boot continues with a short in-app reveal only after runtime starts; no artificial loading delay. Cold start never show sensitive data before PIN.
- Reports/PDF: light print-safe wordmark; no logo as giant watermark; footer page numbers and user-maintained statement disclaimer.
- Email header: clean horizontal wordmark; no embedded sensitive totals in subject/body by default.
- Manrope family (officially licensed font bundle; use assets with licensing notice), regular/medium/bold; numeric text tabular via font features if supported, fallback well-tested for Gujarati/Hindi/other scripts and currency signs.

## 3. Design tokens [U-03]

Central `ValuFiTheme`, semantic ColorScheme extensions, Typography, Spacing, Radii, Elevation, Motion. Never pass literal color values throughout features; chart palette and status tokens semantic. Test contrast on final combinations (not all brand greens are suitable for small text on white). Values proposed then tune after accessibility testing.

| Token | Light | Dark | Use |
|---|---|---|---|
| brandDeep | #0B3027 | #0B3027 | brand surfaces/logo |
| brandInk | #12392F | #B4F1D1 | brand text on matching surfaces |
| primary | #00835F | #52DDA0 | accent/selected actions |
| onPrimary | #FFFFFF | #0B3027 | test contrast; darken light primary for small text/buttons if needed |
| growthMint | #52DDA0 | #52DDA0 | accent/positive chart, not small light text |
| paleMint | #B4F1D1 | #B4F1D1 | selection/background |
| background | #F3F8F5 | #091B16 | scaffold |
| surface | #FFFFFF | #122820 | cards/forms |
| surfaceAlt | #EAF2ED | #18392D | secondary container |
| textPrimary | #12261E | #EDF7F0 | normal text |
| textSecondary | #526C61 | #A7C0B2 | helper/meta |
| divider | #D8E5DD | #2B493C | boundaries |
| income | #06734F | #6CE6AD | positive values + arrow/sign |
| expense | #AA3B43 | #FFA5AA | negative values + arrow/sign |
| warning | #925712 | #FFC77C | pending/over budget |
| info | #255A9A | #A8CFFF | neutral/transfer |
| disabled | semantic reduced emphasis | semantic reduced emphasis | not intentionally unreadable |
| AMOLED background | n/a | #000000 | optional, separate surfaces |

Typography (logical sp; dynamic type supports 200%, wrap/scroll instead of clipping): hero amount 34–38 / line 42–46 semibold-bold, page heading 26/34 bold, section heading 18–20/26, card value 22–28/34, item title 15–16/22 semibold, body 14–16/22, labels 13–14/20, caption 12–13/18. Never hide meaning behind only tiny captions. Amounts use familiar Indian grouping (₹1,24,500.00), signs for transaction direction (+₹, −₹), native currency and locale service; long values shrink only within readable limits or wrap/scroll. Masking displays `••••` rather than 0/incorrect placeholder.

Spacing in logical dp: 4, 8, 12, 16, 20, 24, 32, 40, 48; screen gutters 20 on phone, 24 on larger; component padding 16; between sections 24–28; safe-area/system bars respected. Radius: 8 input small, 12 chips, 16 forms, 20 cards, 24 hero/bottom sheet, full pill only when useful. Hairline 1dp borders; very subtle shadow, avoid heavy black elevation. Icons 20–24 line style with 48×48 min touch target (platform requirements may vary); consistent direction arrows. Primary CTA height ≥52, secondary ≥48; sticky CTA above keyboard/bottom inset when appropriate. Use haptics lightly on confirmed action, not every scroll.

## 4. Navigation, app lifecycle and route rules [U-04]

Bottom destinations: **Home | Activity | Accounts | Insights | More**. A central/anchored quick-add button (not an unlabeled destination) opens action sheet: Income, Expense, Transfer, Pending payment, Scan receipt (feature-gated). Keep primary navigation stable; can avoid FAB if accessibility collision; no more than five tabs. Each tab retains scroll position and filters; drill-down uses nested stacks and clear back. More contains Goals, Budgets, Clients/Projects, Reminders, Vault, Backup, Profile, Settings, Support, Refer. MVP hide unimplemented modules (feature flags), not dead-end buttons.

```mermaid
flowchart TD
  Launch["Native splash"] --> Boot["Load local config + vault metadata"]
  Boot --> New["First launch: welcome / signup"]
  Boot --> Known["Enrolled device: locked"]
  New --> Verify["Email verify + secure account enrollment"]
  Verify --> PIN["Create PIN, confirm, optional biometric"]
  PIN --> Setup["Currency, optional setup"]
  Setup --> Home["Home shell"]
  Known --> Unlock["PIN / biometric"]
  Unlock --> Home
  Home --> Activity["Activity / quick add"]
  Home --> Accounts["Accounts / cash / cards"]
  Home --> Insights["Insights / statements"]
  Home --> More["More / profile / goals / backup"]
  Home -->|"background / timeout"| Known
```

GoRouter guards based on explicit states booting, not_enrolled, email_pending, enrolling_security, local_locked, local_unlocked, account_session_expired, deletion_pending. Network expiry never exposes locked data; enrolled offline users can still access their local vault after unlock, cloud actions reauthenticate. Deep links (referral/invite, notifications, report actions) resolve through safe route and lock gates; reject unknown links, never accept sensitive data in URLs. No sensitive frame in task switcher before lock overlay; on resume initial route is lock if policy demands. Navigation transitions interrupted cleanly when lock occurs. Prevent double-tap/post and re-entrant modal. In app switch/back lock promptly; don't show last screen before unlock.

## 5. Screen inventory and behavior [U-05]

IDs stable; route examples are proposed and may be refined with implementation. Tests refer to screen ID. Common each data screen: loading (minimal skeleton only while genuinely needed), first-use empty state with meaningful action, populated, filtered-empty/reset, recoverable error/retry, offline info (only if relevant), permission denied, archived/read-only and success; no placeholder behavior. Show unsaved changes confirmation. For long lists use slivers/lazy builder, pagination, stable keys and pull-to-refresh only for applicable source.

| ID / route | Screen / requirement | Composition and interactions |
|---|---|---|
| S01 /boot | Native splash and boot | center logo, safe background, no mock delay; restore/migration status if necessary; recovery route on real failure |
| S02 /welcome | Onboarding | 2–3 short screens: track, protect, backup; skip; CTA Create account / Sign in; privacy link |
| S03 /signup | Minimal signup | name, email, optional referral collapsed/visible label, consent checkbox and policy links; Continue disabled until valid; optional Google only when implemented |
| S04 /verify | Email verification | masked address, accessible single OTP input visually segmented, paste/auto-fill if OS supports, resend countdown from actual API, change email, offline/retry/limit state |
| S05 /account-security | Secure account enrollment | passkey/device enrollment explanation and action; explain email verification is not vault recovery; cancel/retry |
| S06 /pin/setup | Create/confirm app PIN | 6 dot slots, accessible numeric keypad, no plain echo; explain unlock and recovery, mismatch/trivial-pattern feedback |
| S07 /biometric/setup | Optional biometrics | platform authentication prompt; skip; device not supported, permission/enrollment guidance |
| S08 /lock | Locked app | compact symbol, personalized first name only if user permits, numeric keypad, biometric action and forgot PIN; no totals; backoff countdown, safe retry |
| S09 /recovery | Account/PIN recovery | email identity verification then stronger/recovery method; clear distinction account vs vault; restore with backup secret or confirmed fresh vault |
| S10 /setup | Initial setup | currency/timezone confirmation, optional first account/earning target; skip optional; guided quick add not mandatory |
| S11 /home | Dashboard | see U-06; period selector, privacy toggle, notification badge, quick actions, target, charts, recent, pending, backup prompt only when helpful |
| S12 /quick-add | Sheet | large actions Income/Expense/Transfer/Pending/Receipt; feature gated; remember defaults; dismiss via back/swipe only if no dirty form |
| S13 /transaction/new | Income/expense | amount prominent keypad/currency, date, account, category, title/payee, expandable method/tag/client/project/UTR/remarks/receipts; sticky Save; validate and show specific errors |
| S14 /transfer/new | Transfer / card repayment | from/to account, amount, date, optional fee separate field/category, remark; show resulting balances/warn insufficient balance; duplicate-account blocked |
| S15 /activity | Transactions | search, date scope, segmented type, filter chips, grouped sticky date rows, signed amount/method/account, pagination, total summary matching query; tap detail |
| S16 /activity/:id | Transaction details | amount/type, status, account/category/date/payer, remarks/receipts, journal/adjustment info optional, edit/duplicate/reverse/trash, exact masked ref |
| S17 /filters | Filter sheet | date, accounts/type/category/tags/status/client/project, amount min/max, reset and Apply/Show count; current filters preserved |
| S18 /categories | Category/method/tag management | editable chips/lists, nested categories, add/rename/archive, icon/color picker; prevent deleting historical data |
| S19 /accounts | Accounts overview | liquid total, bank/cash/wallet cards, separate liabilities/cards; Add account, transfer/cash action, privacy toggle; show no active bank link claims |
| S20 /accounts/new | Add/edit financial account | kind, label, opening balance/date/currency; optional bank metadata collapsed; explain sensitive account number local-only; no required numbers |
| S21 /accounts/:id | Account detail | balance trend, account info masked, view after fresh PIN/biometric, account statement, recent account activity, reconcile/archive |
| S22 /cash/:id | Cash wallet | cash-in-hand, cash received/expense, bank withdrawal/deposit transfer actions, cash history and reconcile |
| S23 /cards | Cards overview | credit outstanding, due/limit, linked debit/card icons, last4 and issuer, add/edit; no full PAN/CVV fields; repayment button |
| S24 /cards/:id | Card detail | liability chart, statement/due, utilization, purchases/repayments, edit metadata, reminders; sensitive reveal local re-auth when necessary |
| S25 /vault | Financial vault | sensitive account details and optional encrypted document list, locked/masked by default; show privacy label; reveal timer and explicit export confirmation |
| S26 /attachments | Receipt / document view | local thumbnail, PDF/image preview, multiple select, capture, redaction prompt, attach/link/remove, size/type errors, permission denial, low storage |
| S27 /insights | Analytics hub | Today/Week/Month/Year/Custom, income vs expense, savings, categories, top payers, highest month, trend; drill-down structured data/table alternatives |
| S28 /insights/detail | Chart drilldown | exact filtered scope, chart with touch highlight, legend, accessible data table, open matching activity; show N/A instead of invalid % |
| S29 /reports | Report builder | period presets/start-end dates, date grouping, filters, type, receipt inclusion optional, masking; Generate statement |
| S30 /reports/preview | PDF preview | on-device generated report, scroll/page navigation, Download PDF, Get via email, Share; reauth/lifecycle guard, regenerate/retry, temp cleanup |
| S31 /reports/email | Email confirmation/status | verified address or explicitly entered recipient, selected document summary, provider disclosure/consent, optional encrypted PDF; queued/sent/failed/unknown accurately |
| S32 /targets | Earnings & savings targets | monthly/yearly/custom cards, target/progress/remaining, chart of history; set/edit/clone; achieved states, nonpositive target validation |
| S33 /targets/edit | Set earning target | period, amount, filter, label and carry settings; show how earned amount is defined |
| S34 /budgets | Budgets | category progress, remaining/over, threshold and rollover, add/edit; color + text, budget doesn't block entry |
| S35 /savings-goals | Savings goals | goal name/target/date, allocate/withdraw, progress, milestone/no duplicate assets; goal detail/history |
| S36 /receivables | Pending payments | shown separately from earned, total outstanding and overdue, filter client/project/state, add receivable, quick Record payment |
| S37 /receivables/:id | Receivable detail | billed, received, remaining, due, timeline, add partial/full payment → journal confirmation, reminder/share, cancel remainder |
| S38 /clients-projects | Clients/projects | local search, grouped list, filters, add/edit/contact fields, actual income/outstanding, project details and associated transactions |
| S39 /invoices | Invoice builder / detail | editable line items, taxes/discounts if configured, due, PDF preview/share; create receivable without posting income |
| S40 /reminders | Calendar/reminders | date list/calendar, bill/goal/receivable/recurrence, upcoming/overdue, snooze/complete/edit, permission denied and OS limitations |
| S41 /recurring | Recurring entries | templates, next due, automatically create draft/confirm settings, skip/pause, generated occurrence list |
| S42 /backup | Backup & restore | Drive connect status, account, last success, backup size/contents, Backup now, schedule/Wi-Fi, Restore, portable file, key setup; explicit failure |
| S43 /restore | Restore wizard | fresh auth, snapshot list/date/count, recovery key, integrity check progress, preview comparison, confirm replace, rollback/error; never show recovered data before unlock |
| S44 /profile | Profile | avatar/name, verified email, dynamic percent/checklist from F02, next optional fields/safety checklist; edit individual fields |
| S45 /referrals | Refer a friend | own unique code, Copy/Share, factual joined count and history; optional referral rules; no fake invited/pending KPI |
| S46 /settings | Settings | grouped Appearance, Preferences, Privacy/Security, Backup, Notifications, Language, Help, About; searchable where useful |
| S47 /privacy-security | Security & privacy | local PIN/change, biometrics, auto-lock, screenshot/hide-balance, device/session list, recovery/backup status, data export/delete, privacy matrix |
| S48 /devices | Devices/sessions | own list/current marker, last seen, revoke confirm and strong reauth, offline state; remote revocation not guaranteed wipe |
| S49 /support | Help/support | FAQ, create feedback ticket, optional sanitized diagnostic preview, version/legal, changelog, rate app |
| S50 /trash | Trash/local history | retained entries, original correction status, undo/restore with confirm, permanently remove attachment, retention info |
| S51 /loans | Future loans/udhaar | principal/interest/EMI, paid/remaining, due reminders, loan draw/repay as balanced journals |
| S52 /investments | Future investments/net worth | manual assets with as-of valuation, liabilities, allocation chart, no trading CTA |
| S53 /subscriptions | Future subscriptions | next due/cycle/monthly equivalent, linked recurrence, pause/cancel reminder |
| S54 /import | Future import/OCR | file picker, mapping/candidate review, duplicate check, confirm staged import, clear errors |
| S55 /ai | Future assistant | privacy/on-device/cloud consent, question/voice/scan, numerical result from tool with date/filter and record drilldown; suggested draft requires user save; fallback offline |
| S56 /workspaces | Future local workspaces | local personal/business scopes, explicit switching/masked preview, no cross-user leakage |
| S57 /notifications | Notification inbox | account announcements and local due events categorized separately; privacy-friendly summaries |
| S58 /onboarding-update | Update/maintenance | real server message and retry; allow safe offline vault where possible; no fake force-update blocking based on unknown state |

## 6. Dashboard visual hierarchy (S11) [U-06]

Example **layout only**, not default production data. Phone screen at 390 logical dp:
1. Safe top margin + compact brand/avatar; "Good morning, Toshak" personalized from local safe preference; date selector "This month" + privacy eye/notifications. If hidden-name setting, neutral greeting.
2. One hero card on deep emerald with small label "Available balance" and large figure. Secondary bank/cash split; liabilities and net worth distinct smaller line or separate card. Use subtle abstract V brand accent only if it does not compete with readability. Tapping hero opens Accounts; eye toggles privacy globally.
3. Quick actions horizontal row: Income, Expense, Transfer, Statement. Tap opens form/statement with semantic feedback.
4. Two-by-two responsive metric group: actual Income, Expenses, Net savings, Pending to receive. At large text scale use one column; pending not included in income. Period applies consistently.
5. Monthly earning target card: configured target, achieved amount, remaining, progress bar; visually clamp bar at 100 but show actual %. If no target show Set target action, not 0/0. Target completed calm celebration, dismissible.
6. Income/expense chart + compact legend and comparison; period drill-down. If empty no meaningless axes/donut. Savings and category chart available lower/hideable; avoid stuffing all graphs above fold.
7. Recent records (latest 5), pending/due reminder, optional backup/profile checklist; show-all links.
8. Bottom destination bar with active icon/label, anchored quick-add. Cards align and use consistent paddings; small phones 320dp no sideways content clipping.
9. Dashboard personalization reorder/hide via explicit edit mode with accessible move buttons, not drag-only. Privacy mode hides all amounts, axis/tooltip values, widget content and sensitive recent references; re-render on change.

## 7. Forms, components and feedback [U-07]

Reusable components: MoneyText (integer/locale/privacy), AmountInput (digit-first, decimal precision, paste validation and overflow), valufi Card/StatCard, ProgressBar/GoalRing, AccountTile, TransactionTile with signed amount, CategoryChip, QuickAction, MaskedValue + RevealAction, PeriodPicker, FilterSheet, EmptyState, ErrorBanner, Skeleton, SecurePinPad, ReceiptTile, ChartLegend and accessible DataTable alternative, ConfirmDialog, SoftToast/Snackbar, BottomActionBar, Avatar, OfflineBadge, LoadingButton, ReportStatus, ProfileProgress, AccessibleSwitch.

- Field labels always visible; placeholder examples optional; keyboard types correct; scroll to first invalid field, preserve drafts/errors; password/PIN fields no auto echo. Disable CTA during submission and use idempotent operation; do not show success until transaction commit/provider status.
- Creation flows: amount focus first, quick defaults, optional details collapsed, keyboard/back support. Transfer clearly from/to, show distinct fee. Receipt capture uses permission explanation immediately before requesting; keep form even if denied.
- Delete/cancel/reconcile/restore/risk operations require contextual confirmation with consequences. Snackbars undo only while compensating transaction is possible; do not cache secrets in undo. Errors plain and actionable; no raw server trace or misleading "bank error."
- Charts: avoid 3D pie; use grouped bars or line for time series, donut only simple distribution, stacked if meaningful, direct labels plus tooltip/tap and textual table summary. Consistent colors independent of color alone. Axis units explicit; no smoothing that invents values. Chart range derived from actual data; negative months supported. Legend selectable, accessible; drill-down filters exact same data and scope.
- Status uses semantic text and icon, not just colored dot; paid/partial/pending/overdue/archived. Pending and earned visually different. Skeleton matches shape; shimmer subtle only while waiting and reduced-motion static. Empty first action includes actual purpose: "Add your first cash wallet" etc., no fake contextual data.
- PIN prompt as secure modal/fullscreen gate; no route query secrets, no screenshot/clipboard. Bank account reveal uses fresh reauth and timed remask; do not show full card PAN (not stored). Export preview gated, no background main-app state shown.
- Notifications text by default generic ("A payment reminder is due") without money/account info; user explicitly chooses display level. PDF preview and share buttons appropriately labeled; "Get via email" confirms action/recipient.

## 8. Motion strategy — premium with performance [U-08]

Default curves: easeOutCubic for entry, easeInCubic for exit, easeInOutCubic for state changes, spring only on intentional tactile interactions (avoid overshoot on numbers/security). Proposed durations: fast 120 ms, standard 200–240 ms, emphasis 300–360 ms, optional reveal 450 ms max. Do not add delay on fast data. Animate opacity/transform where possible, not repeated expensive layout. Separate controller disposal and lifecycle guards.

| Interaction | Motion spec | Reduced motion / safety |
|---|---|---|
| Native splash → in-app boot | OS splash then logo opacity/scale .96→1 over ~280ms only if needed | skip reveal; never wait for animation if data ready |
| First onboarding pages | horizontal 260–300ms, content fade, stable CTA | instant or subtle fade; no auto-advance |
| PIN entry | dot scale/opacity ~120ms, gentle confirmation haptic; brief shake + text on wrong PIN | no shake, text/accessible announcement; no PIN echo |
| Unlock to home | 220ms fade/translate ≤8dp AFTER auth; no sensitive pre-render | instant after secure gate |
| Tab switch | shared stable nav, content fade 160–200ms; preserve scroll | instant |
| Page/modal bottom sheet | 240–300ms, platform back swipe, rounded top; no oversized bounce | default platform non-motion path |
| Quick add button | press scale .96, 100ms, icon cross/plus only if state meaningful | static feedback/ripple |
| Income/expense save | button loading→success, small check 180–250ms, update list after commit | text/sound-free confirmation, state only |
| Balance update | once, short numeric interpolation 240–360ms after confirmed change; exact final integer | immediate exact value; privacy masked never animate digits |
| Target progress | 300ms fill, ring/bar, one-time subtle celebration on actual achievement (no confetti overload) | immediate progress + accessible achieved message |
| Graph initial/period change | 220–350ms grow/morph only comparable data; stable axes, no animation during scroll | static chart with text table |
| Receipt attachment | thumbnail fade 150ms; photo/file selection native | instant |
| Toast/feedback | slide ≤8dp + fade 180ms, visible long enough | static text; semantic announce |
| Reorder dashboard | drag lift 120ms, spring settle; accessible Move up/down alternative | immediate reorder |
| Restore/backup progress | determinate progress based on actual bytes/steps, indeterminate only when unknown | static percent/label; no fake 99% |
| Sensitive reveal | no animated digits; instantly reveal after authorized and instantly mask/lock | same, zero transition on lock |

Use Flutter AnimatedSwitcher, TweenAnimationBuilder, AnimatedContainer, explicit AnimationController only for meaningful orchestration, Rive/Lottie optional for branded celebration/splash if CPU/memory tested, no remote animation loading. Use MediaQuery.disableAnimations/accessibility settings, user Reduce Motion toggle; keep UI actionable during transition. Do not loop decorative effects, parallax behind graphs, blur whole lists, animate 100 rows simultaneously, or keep ticker active on offstage tab. Prefer RepaintBoundary only measured benefit, memoized selected derived states, const widgets and ListView.builder/slivers, isolate CPU-heavy export/OCR. Test animation when app background locks mid-flight. No sensitive numbers in screenshots or motion replay logs.

## 9. Responsive, accessible, localized UI [U-09]

- Logical widths 320/360/390/430 plus tablet and landscape. Constraint-based grid (one/two columns, adaptive rails/tablet two-pane where useful), SafeArea, keyboard insets, no fixed pixel heights for text-heavy elements. RTL/localization-ready strings via ARB; currency/date/relative labels localized. English default, Hindi next. Avoid embedding text in raster except brand logo.
- Touch targets ~48dp, visible focus, TalkBack/VoiceOver reading order, accessible keypad labels, state/status announcement, icon buttons tooltip, semantic graph alternatives. Contrast target WCAG AA where applicable; test light/dark/AMOLED; do not encode income/expense only by color. Support 200% scaling and system bold text for core flows.
- Performance targets (measure on representative mid-range Android; not guarantees): smooth 60fps / 16.7ms frame budget for common interactions, p95 jank monitored, cold start screen responsive typically within 2s on selected benchmark device, unlock/query <500ms where data volume allows, quick record under 10s for practiced user, 100k-record dataset list/summary tested. Define benchmark fixture and device in QA report; optimize real traces.
- Privacy: hide balances respected in all themes/copy/accessible strings. TalkBack still announces masked state, not original sensitive value. Global lock state overrides open sheets, route restoration, widgets. Android screenshot protections and iOS limitations explained by security docs.
- Empty/read-only/offline: don't flash error banner for normal offline ledger usage. Only cloud-dependent features display "Internet required—your records remain available." Avoid blocking home with failed remote config. Use accessible nonmodal status for report/backup success.
- Admin web design: desktop responsive table/sidebar with ValuFi logo/green accents, clear filters, pagination, permission states, no financial cards/screen, MFA/reauth and audit confirmation. Redact email for support where allowed. No mobile finance UI imitation.

## 10. UI acceptance checklist [U-10]

For each screen: stable ID and route; PRD feature linked; all states implemented/feature-gated; reusable theme tokens; local/remote source correct; no mock data in prod; user can complete/back/cancel; form validators and idempotency; animation reduced motion; keyboard/large text; screen reader and focus order; dark/light; device screenshots checked; no overflows/clipping; lock-on-background and masking; no sensitive logs; loading/error accessible; tests and manual device run documented. For core dashboards/amounts compare screenshots and report totals against same ledger fixture. Native icons/splash real Android launcher masks + iOS simulator/device when available. Agent must document any unverified scenario rather than claiming production-ready.
