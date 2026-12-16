# Implementation Checklist

> The single source of truth for progress. Update it at the end of every task. A test counts as **passed** only if it was executed and the result is recorded here.
>
> Status legend: `[ ]` not started · `[~]` in progress · `[x]` done · `[!]` blocked

## Phase approval status

| Phase | Status | Approved by / date |
|---|---|---|
| 0: Architecture & Planning | **Approved** | Product owner, in chat, 2026-10-26 |
| 1: Foundation & Security | **Complete; accepted by the product owner with open hosted items carried into Phase 2 (see "Open before Phase 1 sign-off")** | Approved to start 2026-10-26; accepted 2026-11-14 (product owner, in chat) |
| 2: Tenant setup & Administration | **All 14 tasks built and tested locally; hosted acceptance pending** (see "Phase 2 acceptance criteria"). Not signed off | Product owner, in chat, 2026-11-14 |
| 3: Public sites & Booking | **All 18 tasks built and reviewed locally; acceptance criterion 6 (page speed) met on 6 of 7 pages after per-hostel rendering (Home still about 3.1 s); hosted acceptance pending. Not signed off.** Started while Phase 2 hosted acceptance is still open. Decision defaults approved 2026-11-22 (see "Phase 3 decisions") | Product owner, in chat, 2026-11-22 ("Start Phase 3 now") |
| 4: Student portal & Allocation | **Started 2026-12-03 while Phase 3 hosted sign-off is still open.** Plan and decision defaults approved 2026-12-03 (see "Phase 4 decisions") | Product owner, in chat, 2026-12-03 ("start phase 4") |
| 5a: Invoices & manual payments | **Started 2026-12-16 while Phase 3 and Phase 4 hosted sign-offs are still open.** Plan and decision defaults approved 2026-12-16 (see "Phase 5a decisions") | Product owner, in chat, 2026-12-16 ("Approve, start task 1") |
| 5b: Gateway integration | Not started (split approved 2026-10-26) | — |
| 6: Notifications, Reports, Operations | Not started | — |
| 7: Security review & Launch | Not started | — |

## Phase 0: Architecture & Planning (2026-10-11)

### Tasks
- [x] Inspect the session workspace: empty, no project.
- [x] Locate the Figma project on disk: `C:\Users\User\Downloads\HMS - Berndaakus` (Figma Make export; Vite + React 19 + Tailwind v4; single `App.tsx` mock; no backend).
- [x] Create the repository `C:\Users\User\hostel-platform` (git initialised, no commits yet) with the product owner's approval.
- [x] Copy the Figma Make export unchanged to `design-reference/figma-make/`. The original was left untouched.
- [x] Light research on Paystack/Hubtel webhook and verify behaviour (fees **not** confirmed; see ADR-0004).
- [x] `docs/PRODUCT_REQUIREMENTS.md`
- [x] `docs/SYSTEM_ARCHITECTURE.md`
- [x] `docs/DATABASE_DESIGN.md`
- [x] `docs/RBAC_MATRIX.md`
- [x] `docs/SECURITY_THREAT_MODEL.md`
- [x] `docs/BOOKING_AND_PAYMENT_FLOWS.md`
- [x] `docs/UI_UX_DESIGN_SYSTEM.md` (contrast ratios computed with a script)
- [x] `docs/DEPLOYMENT_AND_OPERATIONS.md`
- [x] `docs/IMPLEMENTATION_PLAN.md`
- [x] `docs/IMPLEMENTATION_CHECKLIST.md`
- [x] ADRs 0001–0006 in `docs/adr/`
- [x] Root `README.md`, `CLAUDE.md` (session-resume instructions) and `.gitignore` (blocks `.env*`)
- [!] Figma design **file** review: blocked until the product owner shares the link.

### Tests
None. This phase is documentation only. No application code, migrations or dependencies were added. Nothing was installed or built.

### Decisions recorded (product owner, in chat, 2026-10-26)
| ID | Decision |
|---|---|
| D-1 | Platform name **AdeStay**. Root domain decided later (placeholder used until first deployment). |
| D-2 | Students verify their email with a 6-digit code before submitting a booking request. |
| D-18 | Code hosted in a **private GitHub repo** (`berndaakus-lab/adestay`). |
| D-19 | Phase 5 split into 5a (invoices + offline payments) and 5b (online gateway). |
| D-20 | Staff and platform admin on shared `app.<domain>`; student portal on each hostel's domain. |
| Student sign-in | Email OTP code (SMS can be added later). |
| Branches | `main` = production, `staging` = development testing; development is pushed directly to `staging`; the product owner merges `staging` into `main`. (Task 1 reached `staging` via PR #1.) |
| Vercel | Product owner connects and configures Vercel personally. |
| Dev database | **Hosted Supabase dev project** (no local Docker). The product owner creates it and puts keys in `.env.local`; keys are never pasted into chat. |

### Also produced in Phase 0
- Client proposal for the first hostel (kept outside the code history; `proposals/` is gitignored).

## Phase 1: Foundation & Security (started 2026-10-26)

### Tasks
- [x] 1. Scaffold Next.js (App Router, TS strict), Tailwind v4, shadcn/ui, ESLint, Vitest, Playwright (2026-10-26)
- [x] 2. Modern Residence design tokens, fonts and base components; component gallery page (2026-10-26)
- [x] 3. Supabase project link + first migrations (tenancy, memberships, residents, permissions, audit log) + seed data — done (2026-10-26); applied to hosted dev by the product owner via SQL Editor (2026-10-26)
- [x] 4. RLS policies, helper functions and pgTAP tenant-isolation tests — done and passing locally (2026-10-26); applied to hosted dev 2026-10-26
- [x] 5. Host → tenant resolution middleware, `getTenantContext`, `requirePermission`, service-role allow-list lint rule — done (2026-10-26); migration `20261026160000` to be applied to hosted dev
- [x] 6. Auth: staff email + password with TOTP MFA for admins; student email OTP — done (2026-11-04). Hosted on staging: staff password sign-in and admin TOTP setup + verification confirmed by the product owner; student email-code sign-in to be confirmed via the staging hostel preview (task 7)
- [x] 7. Public, staff and platform shells; 404 / 403 / suspended pages — done locally (2026-11-04); migration `20261104120000` to be applied; staging preview needs product-owner approval (see task 7 notes)
- [x] 8. GitHub Actions CI and `.env.example` — done (2026-11-10)

### Blockers / needs from product owner
- [x] Hosted Supabase dev project created; keys are in Vercel environment variables (product owner, 2026-10-26).
- [ ] **Apply migrations to the hosted dev project** the same way as ugs-kitchen-v2 (product owner decision, 2026-10-26): `npm run db:bundle` writes `supabase/.temp/apply-all.sql` (all migrations + dev seed, gitignored); the product owner pastes it into the Supabase SQL Editor and runs it once. Later migrations: `npm run db:bundle -- --since <last applied timestamp> --no-seed`. Record the last applied migration here after each run.
- Last migration applied to hosted dev: **`20261122190000_add_booking_staff_decisions.sql`** (product owner, SQL Editor, 2026-11-22; read-only catalog check showed all 12 migrations after `20261114120000` as applied). **Next bundle: `npm run db:bundle -- --since 20261122190000 --no-seed`.** A first bundle from `20261114120000` failed on its first statement with 42704 and changed nothing, because `20261114130000` through `20261122110000` were already applied but not recorded here. Earlier: `20261114120000_add_staff_and_profile_admin.sql` (product owner, SQL Editor, 2026-11-14, file with only that migration; applied without errors). Before that, confirmed 2026-11-14 with a catalog query: 20261104100000, 20261104120000, 20261114100000 (complete) and 20261114110000 present; 20261114120000 absent). A re-run of a bundle that included 20261114110000 failed with 42723 "function room_type_capacity already exists" and changed nothing. Earlier: `20261026160000_add_server_access_rpcs.sql` (inferred 2026-11-04). Before that: `20261026150000_add_authorization_helpers_and_rls.sql` (product owner, SQL Editor, 2026-10-26; check `residents_select` policy exists → true). Earlier: migrations 20261026130000-130300 + dev seed. `postgres` bypasses RLS: confirmed true.
- [ ] For local runs of the app against the hosted project (from task 5): `vercel env pull .env.local` or create `.env.local` manually.
- [ ] **Task 6 hosted setup (product owner, Supabase dashboard)** — see DEPLOYMENT_AND_OPERATIONS §3a: URL configuration (Site URL + `/auth/callback` redirect URLs), minimum password length 12, TOTP MFA enabled, Magic Link email template shows `{{ .Token }}`, OTP expiry 600 s. Then apply migrations `20261026160000` and `20261104100000`, create demo accounts and run `supabase/dev/link-demo-users.sql`.
- [ ] **D-9 email provider** needed before students outside the Supabase team can receive codes: Supabase's built-in email only delivers to project team members and is heavily rate-limited.

### Test results
| Date | Task | Command | Result |
|---|---|---|---|
| 2026-10-26 | 1 | `npm run typecheck` (next typegen + tsc) | Passed |
| 2026-10-26 | 1 | `npm run lint` | Passed, 0 problems |
| 2026-10-26 | 1 | `npm test` (Vitest 5.0.5) | 2/2 passed |
| 2026-10-26 | 1 | `npm run build` (Next 16.4.3) | Succeeded |
| 2026-10-26 | 1 | `CI=1 npx playwright test` (desktop + mobile Chromium, production server) | 2/2 passed |

| 2026-10-26 | 2 | `npm run typecheck` | Passed |
| 2026-10-26 | 2 | `npm run lint` | Passed, 0 problems |
| 2026-10-26 | 2 | `npm test` (contrast, money, status, utils) | 44/44 passed |
| 2026-10-26 | 2 | `npm run build` | Succeeded (/, /design-system static) |
| 2026-10-26 | 2 | `CI=1 npx playwright test` (smoke + axe WCAG 2.2 AA, desktop + mobile) | 6/6 passed, after fixing 1 axe failure (scrollable table not keyboard-focusable on mobile) |

| 2026-10-26 | 3 | `npm run test:db` (migrations + seed in PGlite; pgTAP 001-004: 18 + 27 + 12 + 3 assertions) | 6/6 passed (60/60 pgTAP assertions) |
| 2026-10-26 | 3 | `npm test` (unit + db) | 50/50 passed |
| 2026-10-26 | 3 | `tests/db/bundle.test.ts` (SQL Editor bundle applies to an empty DB) | 1/1 passed |
| 2026-10-26 | 3 | `npm run typecheck`, `npm run lint`, `npm run build` | Passed / 0 problems / succeeded |
| 2026-10-26 | 3 | `CI=1 npx playwright test` | 6/6 passed |

| 2026-10-26 | 4 | `npm run test:db` (pgTAP 001-005: 23 + 27 + 12 + 3 + 52 assertions, + migrations, seed, bundle) | 8/8 passed (117/117 pgTAP assertions) |
| 2026-10-26 | 4 | Mutation check: `residents_select` replaced with `using (true)` | Isolation suite failed as expected (tests catch a broken policy) |
| 2026-10-26 | 4 | `npm test` (unit + db) | 52/52 passed |
| 2026-10-26 | 4 | `npm run typecheck`, `npm run lint`, `npm run build` | Passed / 0 problems / succeeded |
| 2026-10-26 | 4 | `CI=1 npx playwright test` | 6/6 passed |

| 2026-10-26 | 5 | `npm test` (unit 76 + db 9 files; pgTAP adds 006 with 12 assertions → 129 total) | 85/85 passed |
| 2026-10-26 | 5 | ESLint probe: file outside allow-list importing the service-role client and reading the key | 3 errors reported (rule works); probe deleted |
| 2026-10-26 | 5 | `npm run lint`, `npm run typecheck`, `npm run build` (proxy compiled) | 0 problems / passed / succeeded |
| 2026-10-26 | 5 | Live production server: app host 200; tenant host without Supabase env 503; spoofed `x-adestay-tenant-id` on app host ignored (200) | As expected |
| 2026-10-26 | 5 | `CI=1 npx playwright test` | 6/6 passed |

| 2026-11-04 | 6 | `npm test` (unit 113 + db 11 files incl. pgTAP 007 last-admin guard and demo-user script) | 124/124 passed |
| 2026-11-04 | 6 | `CI=1 npx playwright test` (smoke, axe on /, /design-system, /sign-in, /forgot-password; auth routing; open-redirect) | 18/18 passed |
| 2026-11-04 | 6 | `npm run lint`, `npm run typecheck`, `npm run build` (sign-in pages as partial prerender) | 0 problems / passed / succeeded |
| 2026-11-04 | 6 | Visual check: /sign-in with validation errors (desktop), /forgot-password (390 px mobile) | Matches design system |
| 2026-11-04 | 6 | **Hosted (Vercel staging + Supabase dev), product owner:** staff password sign-in → /account; account with no memberships, MFA not required ("Not used"), "Your hostels" empty via `my_memberships` | Passed — confirms Supabase connection, Vercel app-host fix and that migration `20261026160000` is applied |

| 2026-11-04 | 6 | **Hosted, product owner:** hostel admin sign-in forced TOTP setup; code accepted; workspace reached | Passed |
| 2026-11-04 | 7 | `npm test` (unit 118 + db 12 files incl. pgTAP 008 slug resolver) | All passed |
| 2026-11-04 | 7 | `CI=1 npx playwright test` (30 tests: 404 status + page, wrong-surface 404, staff/platform redirects, landing link, axe incl. 404 page) | 30/30 passed |
| 2026-11-04 | 7 | Live server: wrong-surface path → `404` + `cache-control: private, no-store`; `/hostel-not-found` → 404 with hostel message | As expected |
| 2026-11-04 | 7 | `npm run lint`, `npm run typecheck`, `npm run build` | 0 problems / passed / succeeded |

| 2026-11-10 | 8 | Full CI sequence locally: typecheck, lint, unit (118), db (12 files), build, bundle check, Playwright (30) | All passed |
| 2026-11-10 | 8 | Bundle check probes: planted `service_role` JWTs (2 shapes) detected; `anon` JWT allowed; real-key mode active when the key is set | As expected |
| 2026-11-10 | 8 | gitleaks 8.30.1 (checksum-verified) over full history | 17 commits, no leaks |
| 2026-11-10 | 8 | `npm audit --omit=dev --audit-level=high` | 0 vulnerabilities (after moving `shadcn` to devDependencies) |

| 2026-11-11 | 8 | **GitHub Actions CI run 42926799246** on `staging` (checks, e2e, security) | All 3 jobs passed |
| 2026-11-11 | close | pgTAP 005 +1 assertion: break-glass grant visible in the tenant's audit log (criterion 5) | 12/12 db files passed (53 assertions in 005) |

### Phase 1 acceptance criteria (IMPLEMENTATION_PLAN §2)
| # | Criterion | Status | Evidence |
|---|---|---|---|
| 1 | typecheck, lint, unit, pgTAP, e2e pass and are recorded | **Met** | Test results above; CI run 42926799246 green |
| 2 | Tenant A gets 0 rows / is denied on tenant B for every Phase 1 table; anon reads nothing private | **Met** (database level) | pgTAP 001 + 005, run as the `anon`/`authenticated` roles with JWT claims exactly as PostgREST does. Not yet repeated over HTTP against the hosted project |
| 3 | Spoofed Host / `x-tenant-id` do not change the tenant | **Met** | Unit tests (proxy strips headers; host alone decides); live server check (task 5) |
| 4 | No membership changes without `staff.manage`; no self-elevation; last admin cannot be removed | **Met** | pgTAP 002, 005 (no direct writes for API roles), 007 (last-admin trigger) |
| 5 | Platform admin aal1 denied, aal2 allowed; no residents without break-glass; grant appears in tenant audit log | **Met** | pgTAP 005, 006; hosted: admin TOTP verified on staging |
| 6 | CI fails if any public table lacks RLS | **Met** | pgTAP 001 in CI db job |
| 7 | Client bundle contains no service-role key (automated) | **Met** | `npm run check:bundle` in CI; planted-key probes detected |
| 8 | Lighthouse accessibility ≥ 95 on sign-in and public shell | **Partly met** | axe WCAG 2.2 AA scans (0 serious/critical) on sign-in, reset, landing, 404, design system; Lighthouse itself not run; public hostel shell not scanned (needs Supabase data) |

### Open before Phase 1 sign-off (product owner)
- [x] Apply migrations `20261104100000` and `20261104120000` on hosted dev (confirmed present 2026-11-14).
- [x] Decide on the staging hostel preview (`/sites/{slug}` outside production): **approved** by the product owner (in chat, 2026-11-14), kept until D-1; off in production.
- [ ] Student email-code sign-in on staging (via the preview) — needs the Magic Link template `{{ .Token }}` and an email on the Supabase team (D-9 for everyone else).
- [ ] Optional: GitHub branch protection on `main` requiring CI.

### Task 8 notes
- `.github/workflows/ci.yml`: jobs **checks**, **e2e** (reuses the build artifact) and **security**; triggers on push to `staging`, PRs into `staging`/`main`, manual dispatch; read-only token; concurrency cancels superseded runs. Actions pinned to current majors (checkout v7, setup-node v7, upload-artifact v7, download-artifact v8).
- Acceptance criterion 6 (CI fails if a public table lacks RLS): pgTAP 001 runs in the db job. Criterion 7 (no service-role key in the client bundle): `npm run check:bundle` runs after the build. The first bundle check used fixed base64 fragments and missed a planted token with a different byte alignment; replaced by decoding every JWT-shaped token.
- `shadcn` moved to devDependencies: it is a build-time CLI/CSS package; its transitive `deepmerge`/`minimatch` advisories (low/moderate) no longer appear in the production audit.
- `.env.example` lists every variable from DEPLOYMENT_AND_OPERATIONS §2 with empty values and comments (including `ADESTAY_TENANT_PREVIEW`).
- Recommended for the product owner (GitHub settings): require the CI checks to pass before merging into `main` (branch protection).

### Task 7 notes
- Database part: migration `20261104120000_add_resolve_tenant_by_slug.sql` (`public.resolve_tenant_by_slug`, public facts only, archived excluded); pgTAP 008 (5 assertions); function whitelist test updated.
- **Hostel sites have their own route tree:** the proxy rewrites a hostel domain internally to `/sites/{slug}/...` (visitors keep clean URLs). Pages call `getSiteTenant(slug)`, which on a hostel domain requires the host to resolve to that same slug, so the slug can never select another tenant. `/sites` typed on a hostel domain is a 404. Implements SYSTEM_ARCHITECTURE §3's `(tenant)` tree.
- **Staging preview of hostel sites — needs product-owner approval:** on the app host, `/sites/{slug}` works outside production (`VERCEL_ENV !== "production"`, can be forced off with `ADESTAY_TENANT_PREVIEW=off`) and shows a "Staging preview" banner. Purpose: test public sites and student email-code sign-in before a domain exists. Deviation from "tenant chosen by host only"; it selects public content only (authorization unchanged) and is off in production.
- Public site shell: header (hostel logo/name, Contact, Student portal), footer, home (hero from profile tagline/about, rooms section with an honest "listings on their way" empty state until Phases 2-3, contact + Ghana Post GPS + landmark directions, call and WhatsApp buttons). Suspended hostels show a "not taking bookings" notice; the student portal stays available (D-16).
- Student portal moved to `/sites/[slug]/portal` (sign-in + placeholder); student actions check the site, so they work on the hostel domain and in preview.
- Staff workspace `/t/[tenantSlug]`: sidebar from the Figma navigation filtered by permissions; unbuilt sections marked "Soon" (not dead links); mobile menu as a disclosure; switch hostel; sign out. Non-members get 404.
- Platform `/platform`: requires MFA + platform admin (404 otherwise); tenant directory through RLS (operational data only).
- `/account` is now the workspace chooser (one hostel → straight to its workspace).
- 404s: the proxy rewrites wrong-surface paths and unknown hosts to targets that raise `notFound()` (a rewrite's own status is not kept by Next.js), with `cache-control: private, no-store` so a host that later becomes a hostel domain is never served a cached 404. Styled 404, "hostel not found", 403 component, suspended notice and error page (shows only a reference id).
- Fixed: `createSupabaseServerClient` now reads cookies before env, so pages using it are never prerendered at build time.
- Not verifiable locally (no Supabase keys): staff shell, platform page and hostel site rendering with data — check on staging.

### Task 6 notes
- Database part: migration `20261104100000_protect_last_hostel_admin.sql` — trigger blocks revoking, demoting or deleting the last active hostel admin of a non-archived tenant (Phase 1 acceptance criterion 4); pgTAP 007 (8 assertions).
- Staff (app host): `/sign-in` (email + password, same error for unknown email or wrong password), `/forgot-password` (same answer whether or not the account exists), `/auth/callback` (PKCE `code` or `token_hash`), `/reset-password` (12-character minimum), `/mfa/setup` (TOTP QR + key), `/mfa/verify`, `/account` (temporary landing until task 7), `/account/continue` (applies MFA policy after sign-in).
- MFA policy (`src/lib/mfa-policy.ts`): hostel admins and platform-admin accounts must enrol and verify TOTP (aal2); other staff optional, but anyone with a verified factor must use it.
- Students (tenant host): `/portal/sign-in` (6-digit email code via `signInWithOtp` + `verifyOtp`, account created on first code), `/portal` placeholder (Phase 4).
- Proxy refreshes the Supabase session cookies (only when an auth cookie is present) and now also enforces which paths exist on which surface, so wrong-surface pages return a real 404 (with partial prerendering a later `notFound()` cannot change the status).
- **Bug fixed from task 5:** on Vercel the deployment hostname (`*.vercel.app`) was treated as an unknown tenant host, so every page returned 404 on staging. App hosts now include `NEXT_PUBLIC_APP_HOST` and Vercel's runtime `VERCEL_URL`, `VERCEL_BRANCH_URL` and `VERCEL_PROJECT_PRODUCTION_URL`.
- Next.js 16 `cacheComponents`: every cookie/header read sits inside `<Suspense>`; auth pages build as partial prerender.
- Open redirects: every `next` parameter passes `safeNextPath` (same-site paths only).
- OTP send rate limit (5/hour/email in SECURITY_THREAT_MODEL §5) relies on Supabase Auth's limits (confirmed as the final approach by the product owner, 2026-11-22; see Phase 3 task 10 notes).
- Lighthouse is not installed; accessibility criterion 8 is covered by axe (WCAG 2.2 AA) scans of the sign-in and reset pages on desktop and mobile.
- `supabase/config.toml` (local CLI only) aligned: password minimum 12, TOTP on, OTP expiry 600 s, `/auth/callback` redirect.

### Task 5 notes
- Next.js 16 renamed `middleware.ts` to **`proxy.ts`** (`src/proxy.ts`, Node.js runtime). Docs that say "middleware" mean this file.
- Database part (DB → API → UI): migration `20261026160000_add_server_access_rpcs.sql` exposes `public.resolve_tenant_by_host`, `public.my_memberships` (effective permissions; admins get the full catalog) and `public.am_i_platform_admin` (aal2 only), because only the `public` schema is on the Data API. pgTAP 006 covers them.
- Proxy (`src/lib/server/tenant/proxy-handler.ts`): strips inbound `x-adestay-*` / `x-tenant-*` headers; app host (and localhost) → app surface; other hosts must resolve to a verified, non-onboarding tenant (else 404); forwards tenant id/slug/status as internal request headers only. 503 for tenant hosts when Supabase env is missing.
- `getTenantContext()` re-resolves the Host itself and ignores the proxy's hint headers (ADR-0005 rule 2.4); request-scoped via React `cache`.
- `requireTenantMember(slug)`, `requirePermission(access, perm, "read" | "action")` (404 for reads, 403 for actions), `requirePlatformAdmin()` in `src/lib/server/authz.ts`; memberships read per request (revocation immediate).
- Tenant resolver cache: 60 s for hits, 15 s for misses, max 1,000 hosts, per server instance.
- Service role: client in `src/lib/server/supabase/admin.ts` (`server-only`). `SERVICE_ROLE_ALLOWLIST` in `eslint.config.mjs` (webhooks, cron, booking lookup, provisioning) enforced by ESLint and by `tests/unit/service-role-allowlist.test.ts`.
- `src/lib/permissions.ts` mirrors the SQL permission catalog; a test fails if they drift.
- New env (optional until D-1): `NEXT_PUBLIC_APP_HOST` (defaults to `localhost`). Session refresh in the proxy comes with auth (task 6).
- Not testable on this machine without Supabase keys: tenant resolution against the hosted database. Can be checked on the Vercel staging deployment by adding its hostname as a verified tenant domain.

### Task 4 notes
- Helpers (`app`, STABLE SECURITY DEFINER, `search_path = ''`): `is_platform_admin` (requires aal2/MFA), `tenant_is_active`, `is_tenant_member`, `is_hostel_admin`, `has_permission`, `my_resident_id`, `has_break_glass`, `can_view_user_profile`, `resolve_tenant_by_host` (verified domains only; normalises case/port/trailing dot; returns status).
- Policies implement RBAC_MATRIX §4 for all 11 Phase 1 tables. Memberships, residents, audit logs and platform admins have **no direct write access** for API roles (RPC-only, Phase 2/3).
- Sensitive resident fields (gender, student ID number, emergency contacts) are protected with **column-level privileges** and read through `public.get_resident_sensitive(id)` (self, or `residents.read_sensitive`). This replaces the `residents_sensitive` view in DATABASE_DESIGN: a security-definer view would bypass RLS.
- Suspension: staff lose access immediately; students keep read access to their own record (D-16). Revocation is immediate (memberships read per query, not from JWT claims).
- Isolation suite (005) covers anon, outsider, hostel admins of two tenants, admin of a suspended tenant, front desk and accounts staff, two students, platform admin with and without MFA, active vs expired break-glass, cross-tenant update attempts, and revocation.
- "Last hostel admin cannot be removed" and "no self-role change" are enforced in the membership RPCs (Phase 2), since API roles cannot write memberships at all.
- Hosted dev check (product owner, 2026-10-26): `select rolbypassrls from pg_roles where rolname = 'postgres'` → **true**. SECURITY DEFINER helpers on forced-RLS tables work on Supabase without recursion.

### Task 3 notes
- Migrations (`supabase/migrations/`): extensions, `app`/`private` schemas and helpers; tenancy (tenants, tenant_domains, tenant_profiles, tenant_settings, platform_admins, platform_access_grants); people and access (user_profiles + auth trigger, permission_sets with the 4 system sets, tenant_memberships, residents); append-only audit_logs with redaction and automatic row-change auditing; `private.rate_limits` + `app.check_rate_limit`.
- Every public table: RLS **enabled and forced**, no policies yet, no anon/authenticated privileges (deny by default until task 4).
- **Local DB testing without Docker:** PGlite (Postgres 18 in WASM, `@electric-sql/pglite` + official `@electric-sql/pglite-pgtap`, dev-only) plus `supabase/tests/support/supabase_shim.sql` (stand-in for Supabase's auth schema and roles; never applied to a real project). The same pgTAP files run on the hosted project with `supabase test db`.
- **Security finding fixed during the task:** API roles could execute `app.*` helper functions because Postgres grants EXECUTE to PUBLIC by default and per-schema default privileges cannot remove that. Each migration now ends with `revoke execute on all functions in schema app from public`, and a pgTAP guard test fails if any app/private function becomes executable by anon or by authenticated beyond a whitelist.
- Doc inconsistency resolved: tenant_profiles updates use the catalog permission `settings.manage` (DATABASE_DESIGN mentioned `settings.branding`, which is not in the catalog).
- To verify on the hosted project: Supabase's `postgres` role bypasses RLS for the forced tables (needed by SECURITY DEFINER helpers and the seed); the `pgtap` extension is enabled before running `supabase test db`.
- Supabase targets Postgres 17; PGlite runs 18, so migrations avoid 18-only features.

### Task 2 notes
- Tokens live in `src/app/globals.css` (hex only); `tests/unit/contrast.test.ts` parses them and checks 24 colour pairs against WCAG AA.
- Accessibility adjustments vs the Phase 0 token table: `--warning` darkened to `#7a5a24`; inputs use `--line-strong` `#858a83` (3:1 for control borders); focus ring uses `--brass-strong` `#7a5e26` (brass `#b69a61` fails 3:1 and stays decorative).
- Controls are 44px tall (buttons, inputs, selects); corners 2px controls / 4px cards.
- Light-only design: `next-themes` removed; the toaster is fixed to light.
- Fonts: Inter + DM Serif Display, self-hosted by `next/font`.
- Shared helpers: `formatGhs` (pesewas → "GH₵ 1,250.00"), status label/tone maps for every workflow state.
- `/design-system` gallery returns 404 when `VERCEL_ENV=production`.
- Shared table container is keyboard-focusable so wide tables scroll on small screens.

### Task 1 notes
- Versions: Next 16.4.3, React 19.3.0, Tailwind v4, shadcn 4.22.1 (radix-nova preset, Lucide icons), Vitest 5.0.5, Playwright 1.64.
- shadcn's preset uses the `cn` package (published by shadcn, repo `shadcn-ui/cn`) instead of `clsx` + `tailwind-merge`.
- `npm run typecheck` runs `next typegen` first because Next 16 generates global route types (`LayoutProps`).
- Next 16 ships its own docs in `node_modules/next/dist/docs/`; `AGENTS.md` (managed by `next dev`) says to read them before writing app code.

## Phase 2: Tenant setup & Administration (started 2026-11-14)

Build order: database (migrations + RLS + pgTAP) → server (actions, RPCs, validation) → UI.

### Tasks
- [x] 1. Inventory tables: booking_periods, room_types, room_type_photos, rooms, beds, bed_blocks, room_type_prices; composite FKs, constraints, audit, RLS (staff + anon published content); pgTAP — done locally (2026-11-14); migration `20261114100000` applied on hosted dev (confirmed 2026-11-14)
- [x] 2. Sellable capacity per room type × period (active beds in active rooms minus overlapping blocks); pgTAP — done locally (2026-11-14); migration `20261114110000` applied on hosted dev (confirmed 2026-11-14)
- [x] 3. Admin RPCs: memberships (invite, change role, revoke; no self-change, no granting unheld permissions, last-admin guard), custom permission sets, profile/settings updates (brand colour contrast); pgTAP — done locally (2026-11-14); migration `20261114120000` applied on hosted dev (2026-11-14)
- [x] 4. Platform RPCs: create tenant (tenant, profile, settings, subdomain; onboarding → active), suspend/restore, domains; aal2; pgTAP — done locally (2026-11-14); migration `20261114130000` applied on hosted dev (confirmed 2026-11-22)
- [x] 5. Storage bucket `tenant-public` + storage RLS (tenant folder, permission, MIME, size); PGlite storage shim — done locally (2026-11-19); migrations `20261119100000` and `20261122100000` applied on hosted dev (confirmed 2026-11-22)
- [x] 6. Zod schemas + server actions for inventory and pricing; brand-colour contrast validator — done locally (2026-11-22); no migration
- [x] 7. Upload pipeline (server-only, `src/lib/server/uploads`): user-session permission check, magic bytes, no SVG, ≤ 5 MB, re-encode with `sharp` (EXIF stripped), server-generated paths, service-role upload; polyglot tests — done locally (2026-11-22); needs hosted migrations `20261119100000` and `20261122100000`
- [x] 8. Provisioning module: tenant wizard action, first-admin invite; staff invite + accept flow — done locally (2026-11-22); migration `20261122120000` applied on hosted dev (confirmed 2026-11-22); Invite user email template still to be set
- [x] 9. CSV import of rooms/beds: strict parser, dry-run preview, one-transaction RPC, ≤ 500 rows — done locally (2026-11-22); migration `20261122130000` applied on hosted dev (confirmed 2026-11-22)
- [x] 10. Custom domains: Vercel Domains API client + verification cron; manual status fallback without a token — done locally (2026-11-22); migration `20261122140000` applied on hosted dev (confirmed 2026-11-22); schedule, token and real domain test open
- [x] 11. Platform UI: tenant wizard, tenant detail (status, domains, admin invite) — done locally (2026-11-22); not yet exercised against hosted Supabase
- [x] 12. Hostel admin UI: profile/branding, settings, staff and permission sets — done locally (2026-11-22); not yet exercised against hosted Supabase
- [x] 13. Inventory UI: periods, room types + photos, rooms/beds, blocks, prices, capacity table, CSV import — done locally (2026-11-22); not yet exercised against hosted Supabase
- [x] 14. E2E + axe (desktop, 360 px), acceptance review — done locally (2026-11-22); criterion 1 and hosted checks remain open

### Decisions (product owner, in chat, 2026-11-14: "Approve defaults")
| Decision | Outcome |
|---|---|
| Staging hostel preview `/sites/{slug}` | Approved; stays until D-1; off in production |
| CSV import of rooms/beds | In scope (task 9); hand-written strict parser (no new dependency), preview before commit, ≤ 500 rows |
| Custom domains | Product owner creates a scoped Vercel token and sets `VERCEL_API_TOKEN`, `VERCEL_PROJECT_ID`, `VERCEL_TEAM_ID`; until then domain status is set manually in the platform UI |
| `sharp` | Approved as a direct dependency (EXIF stripping by re-encoding) |
| Invites | Supabase `inviteUserByEmail` from the allow-listed provisioning module; membership `invited` → `active` on first sign-in with that email. Needs D-9 for addresses outside the Supabase team |
| Room photos | Public `tenant-public` bucket (DATABASE_DESIGN §6); private bucket waits for Phase 5a |
| Upload path (2026-11-22) | **Server-only.** The product owner first chose the user session, then changed to server-only in chat the same day. API roles cannot insert into `tenant-public`; `src/lib/server/uploads/**` is added to `SERVICE_ROLE_ALLOWLIST` |
| D-9 email provider, D-1 root domain | Still open (Resend or Postmark recommended; D-1 needed for "subdomain live" in acceptance criterion 1) |

### Test results
| Date | Task | Command | Result |
|---|---|---|---|
| 2026-11-14 | 1 | `npm run test:db` (12 → 13 files; new pgTAP 009 with 54 assertions; 001 updated to 18 tables, anon read list and "anon writes nothing") | 13/13 passed |
| 2026-11-14 | 1 | Mutation check: `rooms_select` changed to `using (true or …)` | 009 failed 6 assertions as expected; migration restored |
| 2026-11-14 | 1 | `npm test` (unit + db) | 131/131 passed |
| 2026-11-14 | 1 | `npm run lint`, `npm run typecheck` | 0 problems / passed |
| 2026-11-14 | 1 | **GitHub Actions CI run 43641651223** on `staging` (commit `c0d9379`) | All 3 jobs passed |
| 2026-11-14 | 2 | `npm run test:db` (14 files; new pgTAP 010 with 24 assertions on a 50-bed hostel) | 14/14 passed |
| 2026-11-14 | 2 | Mutation checks: (a) released blocks counted as live; (b) permission check removed from `public.room_type_capacity` | (a) 2 assertions failed, (b) 5 failed, as expected; migration restored |
| 2026-11-14 | 2 | `npm test` (unit + db), `npm run lint`, `npm run typecheck` | 132/132 passed / 0 problems / passed |
| 2026-11-14 | 2 | **GitHub Actions CI run 43645173872** on `staging` (commit `f16ca60`) | Passed |
| 2026-11-14 | 3 | `npm run test:db` (15 files; new pgTAP 011 with 52 assertions; 001 whitelist adds `brand_color_is_readable`) | 15/15 passed |
| 2026-11-14 | 3 | Mutation checks: (a) "cannot change your own membership" guard removed; (b) confirmed-email requirement removed from `accept_my_invitations` | (a) admin demoted themselves and the file aborted at the next invite ("not allowed"); (b) 2 assertions failed; migration restored both times |
| 2026-11-14 | 3 | `npm test` (unit + db), `npm run lint`, `npm run typecheck` | 133/133 passed / 0 problems / passed |
| 2026-11-14 | 3 | **GitHub Actions CI run 43647640224** on `staging` (commit `800365d`) | Passed |
| 2026-11-14 | 3 | **Hosted dev, product owner:** SQL Editor, file with only `20261114120000` | Applied without errors |
| 2026-11-14 | 4 | `npm run test:db` (16 files; new pgTAP 012 with 50 assertions; 011 re-run against the refactored `invite_staff_member`) | 16/16 passed |
| 2026-11-14 | 4 | Mutation checks: (a) "custom domain cannot be under the platform domain" removed; (b) "no platform invite once an active admin exists" removed | (a) 2 assertions failed, (b) 1 failed, as expected; migration restored |
| 2026-11-14 | 4 | `npm test` (unit + db), `npm run lint`, `npm run typecheck` | 134/134 passed / 0 problems / passed |
| 2026-11-14 | 4 | **GitHub Actions CI run 43648925464** on `staging` (commit `b4f0b55`) | Passed |
| 2026-11-19 | 5 | `npm run test:db` (17 files; new pgTAP 013 with 25 assertions; 001 whitelist adds `can_manage_public_asset`) | 17/17 passed |
| 2026-11-19 | 5 | Mutation checks: (a) "room type belongs to this hostel" changed from `and` to `or`; (b) server-generated name check removed | (a) 5 assertions failed, (b) 4 failed, as expected; migration restored |
| 2026-11-19 | 5 | `npm test` (unit + db), `npm run lint`, `npm run typecheck` | 135/135 passed / 0 problems / passed |
| 2026-11-19 | 5 | **GitHub Actions CI run 44637236559** on `staging` (commit `c04fe80`) | Passed |
| 2026-11-22 | 5 (revised) | `npm run test:db` (pgTAP 013 now 30 assertions: permission check, no direct inserts, service role can write) | 17/17 passed |
| 2026-11-22 | 5 (revised) | Mutation check: old insert policy left in place | 3 assertions failed, as expected; migration restored |
| 2026-11-22 | 5 (revised) | `npm test` (unit + db), `npm run lint`, `npm run typecheck` | 135/135 passed / 0 problems / passed |
| 2026-11-22 | 5 (revised) | **GitHub Actions CI run 44994656670** on `staging` (commit `6967b55`) | Passed |
| 2026-11-22 | 6 | `npm test` (14 files: new validation and action tests; TS brand-colour rule compared with the SQL function across the colour space) | 209/209 passed |
| 2026-11-22 | 6 | Mutation checks on `runAction`: (a) permission check removed; (b) session + MFA check removed | 2 tests failed each, as expected; file restored |
| 2026-11-22 | 6 | PGlite probe: every column the actions write is granted to `authenticated`; update schema with id parses correctly | Passed (probe not kept) |
| 2026-11-22 | 6 | `npm run lint`, `npm run typecheck`, `npm run build` | 0 problems / passed / succeeded |
| 2026-11-22 | 6 | `npm audit --omit=dev --audit-level=high` | No high/critical; 1 **moderate** advisory group on `next` 16.0.0-16.4.4 (installed 16.4.3; fix in later 16.4.x) |
| 2026-11-22 | 6 | PGlite probe: active hostel admin with an **aal1** JWT inserts into `room_types` | **Write succeeded: open security finding, see task 6 notes** |
| 2026-11-22 | security | `next` and `eslint-config-next` upgraded 16.4.3 → 16.4.6: `npm audit --omit=dev` | 0 vulnerabilities (full `npm audit` still reports 10 moderate, all in dev dependencies; not changed here) |
| 2026-11-22 | security | After the upgrade: `npm run typecheck`, `npm run lint`, `npm test`, `npm run build`, `npm run check:bundle`, `CI=1 npx playwright test` | passed / passed / 209/209 / succeeded / clean (22 files, 3 checks) / 30/30 |
| 2026-11-22 | 6 | **GitHub Actions CI run 44995493881** on `staging` (commit `c10dabb`) | Passed |
| 2026-11-22 | MFA fix | `npm test` (14 Vitest files incl. new pgTAP 014 with 30 assertions; 005 and 012 admin sessions now aal2) | 210/210 passed |
| 2026-11-22 | MFA fix | Mutation checks: (a) policy always true; (b) check removed from `has_permission` | (a) 16 assertions failed, (b) 11 failed, as expected; migration restored |
| 2026-11-22 | MFA fix | `npm run lint`, `npm run typecheck`, `CI=1 npx playwright test` | 0 problems / passed / 30/30 passed |
| 2026-11-22 | MFA fix | Rebased on `next` 16.4.6, then: `npm test`, lint, typecheck, `npm run build` (4 runs), `npm run check:bundle`, `CI=1 npx playwright test`, `npm audit --omit=dev` | 210/210 / 0 problems / passed / 4 of 4 succeeded / clean / 30/30 / 0 vulnerabilities. On 16.4.3, 2 of 4 builds had stopped with a Next.js `SecurityFatalError` upgrade notice |
| 2026-11-22 | MFA fix | **GitHub Actions CI run 44996918816** on `staging` (commit `7af9d89`) | Passed |
| 2026-11-22 | 7 | `npm test` (16 files; new image-processing tests with real `sharp` and upload-action tests: SVG, HTML, PDF, GIF, appended and JPEG-comment polyglots, truncated file, > 5 MB, decompression bomb, EXIF/GPS) | 251/251 passed |
| 2026-11-22 | 7 | Mutation checks: (a) file-type checks removed; (b) metadata kept; (c) database permission check removed | 3, 3 and 2 tests failed, as expected; files restored |
| 2026-11-22 | 7 | `npm run lint`, `npm run typecheck`, `npm run build` (2 runs), `npm run check:bundle`, `CI=1 npx playwright test`, `npm audit --omit=dev` | 0 problems / passed / 2 of 2 succeeded / clean / 30/30 / 0 vulnerabilities |
| 2026-11-22 | 7 | **GitHub Actions CI run 44997609463** on `staging` (commit `510f10d`) | Passed |
| 2026-11-22 | 8 | `npm test` (17 files; new provisioning action tests and pgTAP 015 with 8 assertions) | 275/275 passed |
| 2026-11-22 | 8 | Mutation checks: (a) platform-admin check removed; (b) existing accounts reported differently; (c) invitation RPC returns all staff | 1 test, 1 test and 2 assertions failed, as expected; files restored |
| 2026-11-22 | 8 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `CI=1 npx playwright test`, `npm audit --omit=dev` | 0 problems / passed / succeeded / clean / 30/30 / 0 vulnerabilities |
| 2026-11-22 | 8 | **GitHub Actions CI run 44998630448** on `staging` (commit `5cd8ba0`) | Passed |
| 2026-11-22 | 9 | `npm test` (18 files; new CSV parser and action tests; pgTAP 016 with 35 assertions, including a 50-bed import) | 312/312 passed |
| 2026-11-22 | 9 | Mutation checks: (a) import continues despite row errors; (b) permission check removed; (c) existing-room check removed | (a) and (c) pgTAP 016 aborted on a duplicate-room error; (b) 5 assertions failed; migration restored |
| 2026-11-22 | 9 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `CI=1 npx playwright test`, `npm audit --omit=dev` | 0 problems / passed / succeeded / clean / 30/30 / 0 vulnerabilities |
| 2026-11-22 | 9 | **GitHub Actions CI run 44999812270** on `staging` (commit `328ce26`) | Passed |
| 2026-11-22 | 10 | `npm test` (19 files; new domain tests with a mocked Vercel API; pgTAP 017 with 19 assertions) | 346/346 passed |
| 2026-11-22 | 10 | Mutation checks: (a) any bearer accepted; (b) DNS state ignored; (c) job may change live domains | 2 tests, 1 test and 4 assertions failed, as expected; files restored |
| 2026-11-22 | 10 | Live production server, `/api/cron/verify-domains`: no header, wrong secret, right secret | 401 / 401 / 200 `skipped: vercel_not_configured` |
| 2026-11-22 | 10 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `CI=1 npx playwright test`, `npm audit --omit=dev` | 0 problems / passed / succeeded / clean / 30/30 / 0 vulnerabilities |
| 2026-11-22 | 10 | **GitHub Actions CI run 45001158642** on `staging` (commit `dac321f`) | Passed |
| 2026-11-22 | 11 | Real pages in Chromium (desktop 1280 px, phone 360 px) against a throwaway fake Supabase API with made-up data: list, wizard, validation, create, resend, activate, domain add, manual status, primary, suspend, restore, bad id | 30/30 flow checks passed; axe WCAG 2.2 AA 0 violations on 12 page states; no horizontal overflow; controls ≥ 44 px; no console errors |
| 2026-11-22 | 11 | `npm test`, `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `CI=1 npx playwright test`, `npm audit --omit=dev` | 346/346 / 0 problems / passed / succeeded / clean / 30/30 / 0 vulnerabilities |
| 2026-11-22 | 11 | **GitHub Actions CI run 45003738657** on `staging` (commit `ef82986`) | Passed |
| 2026-11-22 | 12 | Real pages in Chromium (desktop 1280 px, phone 360 px) against a throwaway fake Supabase API with made-up data: admin, manager (read-only), front desk (no access), admin without MFA; profile, colours, real image uploads incl. a photo over 4 MB, booking rules, team, permission sets | 60/60 flow checks passed; axe WCAG 2.2 AA 0 violations; no horizontal overflow; controls ≥ 44 px |
| 2026-11-22 | 12 | Mutation checks: (a) `settings.read` allowed to edit; (b) system-set guard removed | 1 test failed each, as expected; file restored |
| 2026-11-22 | 12 | `npm test`, `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `CI=1 npx playwright test`, `npm audit --omit=dev` | 389/389 / 0 problems / passed / succeeded / clean / 30/30 / 0 vulnerabilities |
| 2026-11-22 | 12 | **GitHub Actions CI run 45004987681** on `staging` (commit `40873a9`) | All 3 jobs passed |
| 2026-11-22 | 13 | Real pages in Chromium (desktop 1280 px, phone 360 px) against a throwaway fake Supabase API with made-up data: full setup of a 50-bed hostel by hand + CSV, photos, blocks, prices, capacity, search, deletes; admin, manager, read-only, pricing-only and no-permission staff | 76/76 flow checks passed; axe WCAG 2.2 AA 0 violations; no horizontal overflow; no console errors. Task 12 flow re-run: 60/60 |
| 2026-11-22 | 13 | `npm test`, `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `CI=1 npx playwright test`, `npm audit --omit=dev` | 402/402 / 0 problems / passed / succeeded / clean / 30/30 / 0 vulnerabilities |
| 2026-11-22 | 13 | **GitHub Actions CI run 45027324277** on `staging` (commit `e75a35d`) | All 3 jobs passed |
| 2026-11-22 | 14 | pgTAP 018: whole Phase 2 journey on the real schema, RPCs and RLS as API roles (onboard, MFA, 50-bed import, capacity, isolation, suspend, restore) | 32/32 assertions passed |
| 2026-11-22 | 14 | `npm run test:e2e:admin` (new; run locally, not yet in CI): real production build in Chromium at 1280 px and 360 px against the committed fake API; axe WCAG 2.2 AA on every main screen and dialog | 18/18 passed |
| 2026-11-22 | 14 | Unit, db, `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `CI=1 npx playwright test`, `npm audit --omit=dev` | 380/380, 23/23 (473 pgTAP assertions in files), 0 problems, passed, succeeded, clean, 30/30, 0 vulnerabilities |

### Task 1 notes
- Migration `20261114100000_create_inventory_and_pricing.sql`. Every table: `tenant_id`, `unique (tenant_id, id)`, composite FKs to parents, RLS enabled and forced, `updated_at` and row-change audit triggers.
- Writes are single-row edits through RLS policies (DATABASE_DESIGN §3 exception for simple edits): `inventory.manage` for periods, room types, photos, rooms, beds, blocks; `pricing.manage` for prices. `tenant_id`, `id` and fixed parent keys (photo's room type, block's bed, price's type/period) are **not** in the UPDATE column grants, so rows cannot be moved to another hostel.
- Reads: anon (and everyone) see open/closed periods, published room types, their photos, and prices of published types in open periods, all only for active hostels. Every member reads periods, room types, photos and prices; rooms, beds and blocks need `inventory.read` or `inventory.manage`; break-glass gives read only. Suspended hostels: staff see nothing, public content disappears.
- Additions within the design (no change of intent): a room can never hold more non-retired beds than its room type's `occupancy` (trigger `app.enforce_room_occupancy`, locks the room row; also checked when a room changes type or occupancy is lowered); period names unique per hostel; price ≤ GH₵ 1,000,000 to catch unit mistakes; photo `storage_path` must sit in `{tenant_id}/room-types/{room_type_id}/`; `stay` is computed through a `CASE` so a backwards period reports a check violation (23514) rather than a range error.
- Bed blocks are never deleted (no DELETE grant): released by setting `released_at`; `created_by`/`released_by` come from the session; a released block is frozen. Overlapping live blocks on one bed are refused by the exclusion constraint (23P01).
- Delete behaviour: deleting a room type is refused while rooms use it; deleting a room removes its beds unless a bed has block history (refused). Later workflow tables will reference beds/periods with `restrict`.
- Hosted dev: first check which Phase 1 migrations are applied (`select to_regprocedure('app.protect_last_hostel_admin()') is not null as m_20261104100000, to_regprocedure('app.resolve_tenant_by_slug(text)') is not null as m_20261104120000;`). If both are true, paste `npm run db:bundle -- --since 20261104120000 --no-seed`; if both are false, `--since 20261026160000`. Record the result in "Last migration applied" above.

### Task 2 notes
- Migration `20261114110000_add_room_type_capacity.sql`. `app.room_type_capacity(tenant, period?)` is the single implementation (SECURITY DEFINER, **no API grants**) so the Phase 3 approval RPC can count every bed under its room-type lock. Staff call `public.room_type_capacity(tenant, period?)`, which returns rows only with `inventory.read`, `inventory.manage` or break-glass (no rows otherwise, consistent with "404 for reads"); not granted to anon, since exact counts are not public (D-4).
- Per room type × non-archived period: `total_beds` (non-retired beds in non-retired rooms), `out_of_service_beds` (bed or room in maintenance), `blocked_beds` (in service but a live block overlaps any day of the period), `sellable_beds`. A bed blocked for part of a period is not sellable for that period. Room types without rooms return zeros rather than no row.
- Acceptance criterion 2 (database part) covered by pgTAP 010: a 50-bed hostel with retired, maintenance, blocked, released-block and boundary-day cases. Live reservations are subtracted in Phase 3 (BOOKING_AND_PAYMENT_FLOWS §3 capacity rule); the UI capacity table comes in task 13.
- Hosted dev: same check as task 1; the bundle `--since 20261104120000 --no-seed` now contains both Phase 2 migrations.

### Task 3 notes
- Migration `20261114120000_add_staff_and_profile_admin.sql`.
- **Membership RPCs** (the only API write path; `tenant_memberships` has no write grants): `invite_staff_member(tenant, email, role, set)`, `accept_my_invitations()`, `change_member_role(membership, role, set)`, `revoke_membership(membership, reason)`. Each re-checks `staff.manage` on the row's own tenant, refuses the caller's own membership, lets only hostel admins create or change hostel admins, and refuses granting permissions the caller does not hold (moot in v1 since `staff.manage` is admin-only, but enforced). The Phase 1 trigger still blocks removing the last active admin. Errors: 42501 not allowed (also for unknown ids), 22023 invalid input, 23505 already member/invited.
- Invitations: email normalised to lower case; re-inviting a former member reopens their row; one open invite per address per hostel (tenant row locked). `accept_my_invitations` activates invites addressed to the caller's **confirmed** email (`auth.users.email_confirmed_at`) — the server calls it after sign-in (task 8). Sending the Supabase invitation email is task 8 (provisioning module). Invitations do not expire (not in the design); can be cancelled with `revoke_membership`.
- Revocation and invitation cancellation write an explicit audit entry with the reason (`membership.revoked`, `membership.invitation_cancelled`) in addition to the row-change audit.
- **Brand colours (criterion 3):** `app.brand_color_is_readable(hex)` requires ≥ 4.5:1 with white text on the colour **and** ≥ 4.5:1 for the colour as text on ivory `#f7f5ef` (UI_UX_DESIGN_SYSTEM §2: brand overrides `--brand`/`--brand-contrast`; the stricter pair covers both uses). CHECK constraints on `tenant_profiles.primary_color` and `accent_color`. The task 6 form validator must use the same rule. Example: `#767676` passes on white (4.54) but fails on ivory, so it is refused.
- Profile hardening: `logo_path`/`hero_image_path` must be `{tenant_id}/branding/<generated>.jpg|png|webp` (no SVG); length limits on tagline, about, address, directions, map URL, policies and terms.
- Column-level UPDATE grants on `tenant_profiles`, `tenant_settings` and `permission_sets` (no `tenant_id`, `is_system`, `key`), so rows cannot be moved between hostels. Custom permission sets remain direct edits under the Phase 1 policies; system sets stay read-only.
- Test shim: `auth.users` gained `email_confirmed_at` (exists on Supabase).
- Hosted dev: same check as task 1; `npm run db:bundle -- --since 20261104120000 --no-seed` now contains the three Phase 2 migrations. If a hosted profile has a low-contrast colour the migration stops with a check violation; set that colour to null first.

### Task 4 notes
- Migration `20261114130000_add_platform_tenant_admin.sql`. All RPCs require `app.is_platform_admin()` (platform admin **and** aal2).
- **Direct platform writes removed:** the Phase 1 policies and grants that let platform admins insert/update `tenants` and insert/update/delete `tenant_domains` (and insert the first profile/settings rows) are dropped, so status changes and domain verification always go through checked, audited RPCs (DATABASE_DESIGN §1: transitions in RPCs). Reads are unchanged. No app code wrote these tables.
- `create_tenant(slug, name, prefix, root_domain?, admin_email?, legal_name?)`: tenant in `onboarding`, unpublished profile (display name = hostel name), default settings, the platform subdomain `{slug}.{root}` as verified + primary when the root domain is passed (wildcard on Vercel, ADR-0005; until D-1 none is created and the staging preview is used), and the first admin invitation. Slug lower-cased, prefix upper-cased; existing constraints give 23505 (duplicate) and 23514 (format, reserved slugs).
- `platform_invite_hostel_admin(tenant, email)`: only while the hostel has **no active** hostel admin (onboarding, or recovery if the admin left); afterwards the hostel's own admins invite staff. Invitation logic is shared with `invite_staff_member` through `app.open_invitation` (same behaviour, 011 still passes).
- `set_tenant_status(tenant, status, reason)`: onboarding → active (needs an invited or active hostel admin), active → suspended (stores time and reason), suspended → active (clears them). Everything else, including archiving, is refused. Each change writes an audit entry with the reason, visible to the hostel's admin (transparency).
- Domains: `add_custom_domain` (normalised; refused under the platform root domain, so a hostel cannot take another's subdomain, T18; 23505 if the hostname is in use), `set_domain_status` (manual pending/verified/failed until task 10; verification details ≤ 8 KB JSON object), `set_primary_domain` (verified only), `remove_domain` (with reason, audited). The primary domain must stay verified and cannot be removed; make another domain primary first.
- RBAC unchanged: a platform admin still cannot read a hostel's settings, memberships or audit log without break-glass. **For the platform UI (task 11)** the tenant detail page needs to show whether the first-admin invitation is open/accepted; that needs a narrow read RPC (invitation email + status only), to be added with task 11.
- Not in this task: hostel admins requesting a custom domain (RBAC §4) — only platform admins add domains in v1 UI; editing tenant name/legal name after creation; archiving/offboarding.
- Hosted dev: `npm run db:bundle -- --since 20261114120000 --no-seed`.

### Task 5 notes
- Migration `20261119100000_create_tenant_public_bucket.sql`: bucket `tenant-public` (public, 5 MB `file_size_limit`, `allowed_mime_types` JPEG/PNG/WebP only, so no SVG at the storage layer) and three policies on `storage.objects`, each limited to this bucket: insert, select (listing) and delete through `app.can_manage_public_asset(name)`. No update policy: objects are never overwritten or renamed (new uploads get new names).
- `app.can_manage_public_asset` accepts only the server-generated shapes `{tenant_id}/branding/<8-64 [a-z0-9-]>.jpg|png|webp` (needs `settings.manage`) and `{tenant_id}/room-types/{room_type_id}/<name>` (needs `inventory.manage` and a room type of that hostel). Traversal, other folders, other extensions and malformed ids are refused before any uuid cast. Suspended hostels, break-glass and anon cannot write. Same path shapes as the `tenant_profiles` and `room_type_photos` constraints.
- Public files are served by public URL; nobody but managers can **list** the bucket.
- PGlite shim: minimal `storage.buckets`, `storage.objects` (RLS on, Supabase's default grants) and `storage.foldername`. Real storage behaviour (bucket limits enforced by the Storage API, policies applied to uploads) must be checked on staging once the upload UI exists (task 13).
- **Upload path (product owner, in chat, 2026-11-22): server-only.** Migration `20261122100000_make_public_uploads_server_only.sql` drops `tenant_public_insert` and adds `public.can_upload_public_asset(name)`. Task 7 must: call that check with the user's session, validate and re-encode the file, then upload with the service role from `src/lib/server/uploads`. Listing and deleting keep their user-session policies. This closes the gap where a staff session could skip the re-encode.
- Hosted dev: bundle from the last applied migration: `--since 20261119100000` if task 5 is applied, `--since 20261114130000` if only task 4 is, `--since 20261114120000` if neither is.
- If the SQL Editor refuses `create policy … on storage.objects` (ownership), tell me; the policies can be created from Storage → Policies with the same expressions.

### Task 6 notes
- `src/lib/server/actions/inventory-actions.ts`: create/update/delete for booking periods, room types, rooms and beds; create/release bed blocks; set/delete prices. Bind the slug in the page (`createRoom.bind(null, tenantSlug)`) for `useActionState`.
- Every action checks, in order: app host, staff session + MFA (`requireStaffSession`, because layouts do not protect Server Actions), membership, permission, then Zod. `tenant_id` comes from the membership, never the form. Queries use the user's session, so RLS stays the final authority; a row RLS hides is reported as "no longer exists".
- `setRoomTypePrice` updates, then inserts: a PostgREST upsert would also write `tenant_id` and parent keys, which the column grants refuse.
- Errors: `src/lib/db-errors.ts` maps Postgres codes to staff messages; raw database text is never shown or logged (code + short reference only).
- Money is typed in cedis and parsed to pesewas without floats (`parseCedisToPesewas`). Datetimes are read as Africa/Accra (UTC+0).
- `src/lib/brand-color.ts` is the form rule (criterion 3); `tests/db/brand-color.test.ts` fails if it drifts from `app.brand_color_is_readable`.
- Room photo rows are not here: they are created with the upload pipeline (task 7). Profile and settings actions come with their UI (task 12).
- No browser or hosted test yet: the actions have no screens until task 13.

### Open security findings (found 2026-11-22, not fixed unless marked `[x]`)
- [x] **`next` 16.4.3 had moderate advisories** (including Cache Components cache disclosure/poisoning, and this project uses Cache Components). Fixed 2026-11-22 by upgrading to 16.4.6 (security fixes landed in 16.4.5). The 16.4.6 docs require no change to `src/proxy.ts` or `next.config.ts`.
- [x] **Hostel-admin MFA was enforced only in the app (fixed locally 2026-11-22).** Migration `20261122110000_enforce_admin_mfa_in_database.sql` adds `app.caller_meets_mfa_policy()` to `is_tenant_member`, `is_hostel_admin` and `has_permission`: an active hostel admin of an active hostel, or a platform-admin account, holds no staff access in any hostel until aal2. `my_memberships` stays readable at aal1 so the app can route them to MFA; their own resident record is unaffected. Applied on hosted dev (confirmed 2026-11-22).
- [ ] **Not covered by that fix:** ordinary staff who enrolled TOTP voluntarily. The app demands their code, but the database still accepts their aal1 session, within their permission set.

### Task 7 notes
- `src/lib/server/uploads/process-image.ts`: the type comes from the first bytes (never the name or browser MIME type) and must match what `sharp` decodes; SVG, PDF, GIF and HTML never reach the decoder. Limits: 5 MB, 40 megapixels. Output is always a fresh WebP with orientation applied and all metadata dropped. Maximum side: logo 800 px, room photo 1920 px, main photo 2400 px.
- `src/lib/server/uploads/public-images.ts`: generates the path, asks `public.can_upload_public_asset` **with the user's session**, processes the file, then stores it with the service role (no overwrite). It is the only upload code that imports the service-role client.
- `src/lib/server/actions/upload-actions.ts`: add/edit/delete room photos (`inventory.manage`), replace/remove logo and main photo (`settings.manage`). If the database row cannot be saved, the new file is removed; a replaced file is removed only after the new path is saved.
- `src/lib/server/staff-action.ts`: the shared host + session/MFA + membership + permission guard, now also used by the inventory actions.
- `sharp` 0.35.5 is a direct, pinned dependency (approved 2026-11-14). `serverActions.bodySizeLimit` is `6mb` (5 MB file + multipart overhead); this setting applies to all Server Actions.
- **Not verified yet:** real uploads through Supabase Storage and Vercel (no keys here; no screen until task 13).
- **Known limit to check on staging:** Vercel documents a request-body limit of about 4.5 MB for Functions, so files between roughly 4.5 and 5 MB may be refused by Vercel before our code runs. Task 13 should shrink large photos in the browser before sending, or the product owner can lower the stated limit to 4 MB. The server still re-encodes everything.

### Task 8 notes
- `src/lib/server/actions/provisioning-actions.ts`. Platform: `createTenant`, `setTenantStatus`, `inviteFirstAdmin`, `resendFirstAdminInvite`. Hostel (`staff.manage`): `inviteStaff`, `resendStaffInvitation`, `changeMemberRole`, `revokeMember`. Every permission decision is made by an RPC with the caller's session; the service role is used only afterwards, to send the email (`src/lib/server/provisioning/invitations.ts`).
- Migration `20261122120000_add_platform_admin_invitation_status.sql`: `public.platform_hostel_admin_invitations(tenant)`, the narrow read planned in task 4 (hostel-admin rows only, email + status, aal2 platform admin). Needed to show and re-send the first-admin invitation without giving platform admins the staff list.
- **Accepting:** `/account/continue` and `/account` call `accept_my_invitations` before reading memberships, so a new hostel admin goes straight to MFA setup. A failure does not block sign-in.
- **New user path:** invitation email → `/auth/callback` (`token_hash`, `type=invite`) → choose a password on `/reset-password` → `/account/continue` → accepted → MFA setup if admin. An expired link falls back to "forgot password", which also works because the invite created the account.
- **Existing user path:** Supabase sends no invite to a confirmed account; the invitation is accepted at their next visit. The staff message is identical in both cases, so a hostel cannot discover who has an AdeStay account. Such a person gets **no email** until the notification work in Phase 6.
- If the email fails, the record is kept and the result says so (`emailSent: false`), so the UI can offer Resend.
- The invite link target comes from the Supabase template and Site URL, not this request's Host header.
- Until D-1, `createTenant` makes no subdomain row; the hostel is reached through the staging preview.
- **Product owner, hosted:** set the Invite user template (DEPLOYMENT_AND_OPERATIONS §3a). Until D-9, invitation emails reach only Supabase project team members.
- **Not verified yet:** a real invitation email and link on staging. Screens come in tasks 11 and 12.

### Task 9 notes
- **File format (one row per room):** `room_type,room,block,floor,beds`. `room_type`, `room` and `beds` are required; `block` and `floor` may be left out. `room_type` is the type's name or slug and must already exist. `beds` is a number (`4` makes beds A-D) or labels (`Left;Right`). Column order and header case do not matter.
- `src/lib/validation/inventory-csv.ts`: hand-written strict parser (no dependency, as decided). Handles BOM, CRLF, quotes and blank spreadsheet rows; refuses bad quoting, unknown or repeated columns, wrong column counts, control characters and more than 500 rooms. Files: 200 KB, UTF-8.
- Migration `20261122130000_add_inventory_import.sql`: `public.import_inventory(tenant, rows, dry_run)` needs `inventory.manage`, validates the whole file, and writes only if every row is valid. **Imports only add:** an existing room number is an error, so re-importing a file changes nothing. Real imports are serialised per hostel and write one summary audit entry (`inventory.imported`) plus the normal row audit.
- Room, block, floor and bed labels allow letters, digits, spaces and `. _ / -` (must start and end with a letter or digit), which refuses spreadsheet formulas (`=`, `+`, `@`) before they can reach a later export.
- `src/lib/server/actions/import-actions.ts`: `previewInventoryImport` and `commitInventoryImport`. Both receive the file and revalidate; the import never relies on an earlier preview. At most 50 row errors are returned, with the total count.
- **Not verified yet:** the import on hosted dev; the screen comes in task 13.

### Task 10 notes
- `src/lib/server/domains/vercel.ts`: add, verify, read and remove project domains. Endpoints checked against Vercel's REST API docs on 2026-11-22 (`POST /v10/projects/{id}/domains`, `GET` and `DELETE /v9/projects/{id}/domains/{domain}`, `POST .../verify`, `GET /v6/domains/{domain}/config`). **Never called against the real API** (no token here); tests use a mocked API.
- A domain becomes `verified` only when Vercel confirms ownership **and** DNS is correctly configured. Network, auth, rate-limit and server errors change nothing. A 409 is shown as "used by another project".
- `src/lib/server/actions/domain-actions.ts`: add, check, set status by hand (only while no token is set), make primary, remove. Removing a custom domain also detaches it from Vercel (T19); if that fails, the admin is told to remove it in Vercel.
- `/api/cron/verify-domains`: `Authorization: Bearer <CRON_SECRET>` in constant time; refuses everything if the secret is missing or under 16 characters; up to 20 domains per run, oldest check first; returns counts only.
- Migration `20261122140000_add_domain_check_recording.sql`: `public.record_domain_check`, service role only. It can only move a non-primary custom domain that is pending or failed, so a DNS or API problem cannot take a live site offline.
- **No `vercel.json` schedule was added** (the product owner manages Vercel). Vercel runs crons on production deployments only, and on Hobby a schedule more frequent than daily fails the deployment. Decision needed: daily on any plan, or every 30 minutes on Pro as SYSTEM_ARCHITECTURE §6 assumes.
- **Product owner, Vercel:** `VERCEL_API_TOKEN`, `VERCEL_PROJECT_ID`, `VERCEL_TEAM_ID` (if on a team), `CRON_SECRET` (16+ characters). Redeploy after setting them.

### Task 11 notes
- `/platform`: hostel list (cards on phones, table from 768 px) with "Add a hostel". `/platform/hostels/new`: three-step form on one page (hostel, web address + reference prefix, first admin). `/platform/hostels/{id}`: status with reason dialogs (activate, suspend, restore), onboarding next steps, hostel admin invitations with Resend, web addresses with DNS records, Check now (Vercel connected) or manual status (not connected), make primary, remove.
- `src/components/forms/form-bits.tsx`: shared `useActionForm`, `FormMessage`, `TextField`, `SelectField` and `ReasonDialog` for tasks 12 and 13.
- **Found by the browser check and fixed:** React clears a form after its action runs, so typed values were lost on a validation error (`useActionForm` prevents this); the status dialog kept its state across a status change; invalid `dl` markup for DNS records; a logo link whose accessible name did not match its text; Next's validation flagged the auth library's `Date.now()` (`createSupabaseServerClient` now calls `connection()`).
- The fake API was a local check only and is not committed. It proves the screens and actions work together, **not** real RLS, Auth or email. Task 14 should turn this into a committed E2E setup.
- **Acceptance criterion 1 (onboard in under 10 minutes on staging) is not yet measured:** it needs the hosted migrations, the Invite user template, D-9 for non-team addresses, and D-1 for "subdomain live".

### Task 12 notes
- `/t/{slug}/settings`: **Profile** (logo, main photo, details, brand colours with a live contrast check, contact, rules, publish), **Booking rules** (hold, extensions, deposit, check-in threshold, student details), **Team** (invite, resend, change role, remove) and **Permission sets** (built-in sets read-only; create from a template, edit, delete).
- Access: Profile for anyone with `settings.read`, `settings.manage` or `staff.manage`; Booking rules need `settings.read` or `settings.manage`; Team and Permission sets need `staff.manage` (hostel admins). `settings.read` alone gets read-only forms. Everyone else gets a 404. Every page repeats the session + MFA, membership and permission check.
- `src/lib/server/actions/settings-actions.ts`: profile, booking rules and custom permission sets. `tenant_id` comes from the membership. `booking_requires_verified_email` is deliberately not editable (D-2), and neither are late fees (Phase 5) or the time zone.
- **Interpretation to confirm:** `tenant_settings.deposit_value` is stored in pesewas for a fixed deposit and as a whole percentage for a percent deposit. The design names the column without a unit.
- Images over 4 MB are shrunk in the browser before upload (`src/lib/prepare-image.ts`) because of the Vercel request limit noted in task 7. The server still validates and re-encodes everything.
- The workspace menu now marks the current section, and Settings is no longer "Soon".
- Brand colours, logo and main photo are stored but the public site does not display them yet (Phase 3).
- The fake API was a local check only and is not committed. It does not prove real RLS, Storage, Auth or email. In development Next logs an "instant validation" message on pages that deliberately redirect or return 404; it does not appear as a page error.

### Task 13 notes
- `/t/{slug}/inventory`: **Capacity** (per period and room type, with setup steps on an empty hostel), **Periods**, **Room types** (with photos and required alt text), **Rooms and beds** (search, filter, 50 per page; room page with beds and date blocks), **Prices** (per period, typed in cedis) and **Import CSV** (template, preview, row errors, confirm).
- Access: the area opens for `inventory.read`, `inventory.manage` or `pricing.manage`. Rooms and capacity need an inventory permission; editing needs `inventory.manage`; prices need `pricing.manage`; import needs `inventory.manage`. Staff with `pricing.manage` alone land on Prices.
- `src/components/forms/record-dialog.tsx`: shared add/edit and confirm dialogs. Each opening starts from current values; refusals such as "still in use" show inside the dialog.
- Blocks are displayed with their real last day (Postgres stores the end as exclusive).
- **Acceptance criterion 2:** a 50-bed hostel was modelled through the real screens (2 beds by hand, 48 by CSV) and showed the expected 50 beds / 1 out of service / 49 sellable. The capacity arithmetic in that run came from the fake API; the real SQL function is covered by pgTAP 010 and the real import by pgTAP 016. The two have not yet run together on hosted Supabase.
- **Not verified on hosted Supabase:** PostgREST embedded reads (`rooms` with `beds`, `beds` with `bed_blocks`), real Storage uploads, and RLS through these screens. Task 14 should cover these.

### Task 14 notes
- `tests/e2e-admin/`: browser tests for platform, settings and inventory, run by `npm run test:e2e:admin`. **Not in CI yet:** GitHub refused the workflow change because this machine's login lacks the `workflow` scope, so the product owner needs to add the CI step (patch kept locally at `supabase/.temp/ci-admin-e2e.patch`). `fake-supabase.mjs` is a local in-memory API with made-up data and needs no secrets. **It does not prove RLS, Auth, Storage or email.**
- `supabase/tests/database/018_phase2_acceptance.test.sql` covers that gap as far as possible locally: the same journey on the real migrations and RLS. It also confirms a single foreign key for each embedded read used by the room screens.
- **Found and fixed:** the public site header link had an accessible name that did not match its visible text (WCAG 2.5.3). The public shell had not been scanned in Phase 1.

### Phase 2 acceptance criteria (IMPLEMENTATION_PLAN §2)
| # | Criterion | Status | Evidence |
|---|---|---|---|
| 1 | Onboard a tenant end to end in under 10 minutes on staging: subdomain live, admin invited | **Not met yet** | Flow works locally (pgTAP 018, E2E). Never run on staging or timed. Hosted migrations are applied; still needs the Invite user template, D-1 (subdomain) and D-9 for addresses outside the Supabase team |
| 2 | Model 50 beds and see correct sellable capacity per room type × period | **Met locally; hosted check pending** | pgTAP 010, 016, 018 on real SQL; E2E through the screens |
| 3 | Brand colour rejects contrast below 4.5:1 | **Met** | Database constraint (pgTAP 011, 018), form rule compared with SQL (`tests/db/brand-color.test.ts`), E2E |
| 4 | Uploads reject non-image, SVG and > 5 MB, and strip EXIF | **Met locally; real Storage pending** | `tests/unit/image-processing.test.ts` with real `sharp`, upload action tests, pgTAP 013, E2E |
| 5 | Suspended site shows the unavailable page; staff are denied | **Met locally; hosted check pending** | pgTAP 012, 018; E2E on the real page |
| 6 | Isolation and RBAC tests extended to all new tables; all pass | **Met** (database level) | pgTAP 001, 009-018 as `anon`/`authenticated` with JWT claims; not yet repeated over HTTP against the hosted project |

### Open before Phase 2 sign-off (product owner)
- [x] Apply pending migrations on hosted dev (confirmed through `20261122190000` on 2026-11-22).
- [ ] Set the Invite user email template (DEPLOYMENT_AND_OPERATIONS §3a).
- [ ] D-1 root domain and wildcard on Vercel; D-9 email provider.
- [ ] Vercel: `VERCEL_API_TOKEN`, `VERCEL_PROJECT_ID`, `VERCEL_TEAM_ID` (if on a team), `CRON_SECRET`; choose the domain-check schedule (the project is on Hobby as of 2026-11-23, so daily at most).
- [x] `deposit_value` units decided 2026-11-22: used only for percent (whole number); a fixed deposit comes from each room price.
- [ ] Decide whether staff who enrolled MFA voluntarily must also be enforced at database level.
- [ ] Run and time the onboarding on staging (criterion 1), including one real upload and one real CSV import.
- [x] CI workflow left unchanged (product owner decision, in chat, 2026-11-22). The admin E2E suite is run manually with `npm run build` then `npm run test:e2e:admin`; CI does not run it.

## Phase 3: Public websites & Booking (started 2026-11-22)

Build order: database (migrations + RLS + pgTAP) → server → UI. Phase 2 remains not signed off; its open items above still apply.

### Tasks
- [x] 1. Booking tables: `booking_requests`, `reservations`; constraints, audit, read-only RLS; pgTAP — done locally (2026-11-22); migration `20261122150000` applied on hosted dev (confirmed 2026-11-22)
- [x] 2. Request submission RPC: student details, reference, price snapshot, idempotency, rate limit — done locally (2026-11-22); migration `20261122160000` applied on hosted dev (confirmed 2026-11-22)
- [x] 3. Capacity with live reservations; public Available / Limited / Full indicator — done locally (2026-11-22); migration `20261122170000` applied on hosted dev (confirmed 2026-11-22)
- [x] 4. Approval RPC with the room-type lock — done locally (2026-11-22); parallel proof is task 8; migration `20261122180000` applied on hosted dev (confirmed 2026-11-22)
- [x] 5. Start review, reject, waitlist, cancel, extend hold, confirm — done locally (2026-11-22); migration `20261122190000` applied on hosted dev (confirmed 2026-11-22)
- [x] 6. Hold expiry; requests stay with staff when a booking window closes — done locally (2026-11-22); migrations `20261122200000` and `20261122210000` **not yet applied on hosted dev**
- [x] 7. Booking lookup RPC (status only) — done locally (2026-11-22); migration `20261122220000` **not yet applied on hosted dev**
- [x] 8. 20-parallel-approvals test on real Postgres — done locally (2026-11-22), run with `npm run test:db:parallel` (not in CI); fix migration `20261122230000` **not yet applied on hosted dev**
- [x] 9. Booking email sender — done locally (2026-11-22), provider-neutral; **no email is delivered until D-9 is decided**; migration `20261122240000` **not yet applied on hosted dev**
- [x] 10. Student code sign-in limits and request submission actions — submission done locally (2026-11-22), no migration; sign-in codes limited by Supabase Auth (product owner decision); **dashboard limits still to be set**
- [x] 11. Rate-limited lookup action — done locally (2026-11-22), no migration; **needs `LOG_REDACTION_SALT` on Vercel** (task 11 notes)
- [x] 12. Staff review actions — done locally (2026-11-23), no migration; screens come in task 17
- [x] 13. Secured hold-expiry job — done locally (2026-11-23); migration `20261123100000` **not yet applied on hosted dev**; **no schedule yet; the project is on Vercel Hobby (at most daily)**
- [x] 14. Branded home, room list and detail, policies and contact pages — done locally (2026-11-23); migration `20261123110000` **not yet applied on hosted dev**; not yet exercised on hosted Supabase or Vercel
- [x] 15. Mobile-first booking form and confirmation page — done locally (2026-11-23); migration `20261123120000` **not yet applied on hosted dev**; real email codes need D-9 for addresses outside the Supabase team
- [x] 16. Booking lookup page — done locally (2026-11-23), no migration; **needs `LOG_REDACTION_SALT` on Vercel and migration `20261122220000` on hosted dev**
- [x] 17. Staff review queue and hold timer — done locally (2026-11-23), no migration; not yet exercised against hosted Supabase
- [~] 18. E2E, accessibility, performance and acceptance review — review done (2026-11-23); per-hostel rendering done (2026-11-24, "Fix rendering now"); **criterion 6 met on 6 of 7 pages, Home not**, see "Phase 3 acceptance criteria"

### Phase 3 decisions (product owner, in chat, 2026-11-22: "Approve defaults")
- D-3 holds (120 h, 1 extension, deposit paid = confirmed); D-4 indicator (Limited = 3 or fewer); D-5 no-show (7 days, Phase 4); D-7 refunds (Phase 5a); D-11 no Turnstile for now; D-14 gender off unless the first hostel separates rooms.
- Staff may mark a hold confirmed with a reason until payments exist (Phase 5a); otherwise every hold expires.
- Overlapping periods: check capacity by the busiest day. `booking_periods` allows overlaps, so a per-period count could sell one bed twice.
- Deposit: fixed = the room price's deposit (`room_type_prices.deposit_minor`); percent = whole-number percentage of the price (`tenant_settings.deposit_value`). This closes the Phase 2 open item on `deposit_value` units.
- Student emails on submitted, approved, rejected, waitlisted and expired, with a staff warning if a send fails.
- Booking window closing: unreviewed and waitlisted requests stay with staff ("Keep for staff", 2026-11-22).
- Hold-expiry schedule (every 15 minutes needs Vercel Pro); dev-only `embedded-postgres` and Lighthouse; house rules shown as plain text.

### Test results
| Date | Task | Command | Result |
|---|---|---|---|
| 2026-11-22 | 1 | `npm test` (unit + db; new pgTAP 019 with 53 assertions; 001 updated to 20 tables) | 404/404 passed |
| 2026-11-22 | 1 | Mutation checks: (a) own-request policy `using (true)`; (b) reservation read allowed to any member; (c) student note kept in audit | 019 failed each time, as expected; migration restored. A first version of (c) changed nothing because the note was still masked by a second rule, so it was redone |
| 2026-11-22 | 1 | `npm run lint`, `npm run typecheck` | 0 problems / passed |
| 2026-11-22 | 2 | `npm test` (unit + db; new pgTAP 020 with 41 assertions) | 405/405 passed |
| 2026-11-22 | 2 | Mutation checks: (a) email verification removed; (b) rate limit removed; (c) period status ignored; (d) retry lookup removed | 020 failed each time, as expected; migration restored |
| 2026-11-22 | 2 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `npm run test:e2e:admin` | 0 problems / passed / succeeded / clean / 18/18 |
| 2026-11-22 | 2 | **GitHub Actions CI** on `staging` (commit `d37da7e`) | Passed |
| 2026-11-22 | 3 | `npm test` (unit + db; new pgTAP 021 with 32 assertions) | 406/406 passed |
| 2026-11-22 | 3 | Mutation checks: (a) overlapping bookings summed; (b) overdue holds counted; (c) Limited threshold changed; (d) unpublished room types listed; (e) staff permission removed | 021 failed each time, as expected; migration restored |
| 2026-11-22 | 3 | `npm run lint`, `npm run typecheck` | 0 problems / passed |
| 2026-11-22 | 3 | **GitHub Actions CI** on `staging` (commit `292052c`) | Passed |
| 2026-11-22 | 4 | `npm test` (unit + db; new pgTAP 022 with 28 assertions) | 407/407 passed |
| 2026-11-22 | 4 | Mutation checks: (a) permission check removed; (b) capacity check removed; (c) status guard removed; (d) blocked student allowed; (e) hostel hold duration ignored | 022 failed each time, as expected; migration restored |
| 2026-11-22 | 4 | `npm run lint`, `npm run typecheck` | 0 problems / passed |
| 2026-11-22 | 4 | **GitHub Actions CI** on `staging` (commit `390607f`) | Passed |
| 2026-11-22 | 5 | `npm test` (unit + db; new pgTAP 023 with 56 assertions) | 408/408 passed |
| 2026-11-22 | 5 | Mutation checks: (a) cancel accepts `bookings.review`; (b) reject allowed from submitted; (c) extension limit removed; (d) overdue capacity check removed; (e) overdue hold not restarted; (f) cancel leaves the reservation live | 023 failed each time, as expected; migration restored |
| 2026-11-22 | 5 | `npm run lint`, `npm run typecheck` | 0 problems / passed |
| 2026-11-22 | 5 | **GitHub Actions CI** on `staging` (commit `acab246`) | Passed |
| 2026-11-22 | 6 | `npm test` (unit + db; new pgTAP 024 with 34 assertions), 5 full runs | **First run: 1 failed, 408 passed; the failing test's name was not captured.** The next 4 runs: 409/409 passed. Cause unknown; treat as a possible flaky test |
| 2026-11-22 | 6 | Mutation checks: (a) one expiry check a second early; (a2) both checks a second early; (b) request not lapsed; (c) suspended hostels included; (d) under-review requests closed; (e) users can run expiry; (f) batch limit ignored | (a) survived because the re-check under the lock still refuses the row; (a2) to (f) failed 024 as expected; migration restored |
| 2026-11-22 | 6 | `npm run lint`, `npm run typecheck` | 0 problems / passed |
| 2026-11-22 | 6 | **GitHub Actions CI** on `staging` (commit `527bd14`, first version of the job) | Passed |
| 2026-11-22 | 6 (decision) | `npm test` with pgTAP 024 updated to 33 assertions, 3 full runs with logs kept | 409/409 passed each time; the earlier single failure did not recur and remains unidentified |
| 2026-11-22 | 6 (decision) | Mutation check: decision migration removed | 024 failed, as expected; migration restored |
| 2026-11-22 | 6 (decision) | `npm run lint`, `npm run typecheck` | 0 problems / passed |
| 2026-11-22 | 6 (decision) | **GitHub Actions CI** on `staging` (commit `639cca8`) | Passed |
| 2026-11-22 | 7 | `npm test` (unit + db; new pgTAP 025 with 31 assertions) | 410/410 passed |
| 2026-11-22 | 7 | Mutation checks: (a) contact not checked; (b) rate limit removed; (c) hostel not checked; (d) prefix altered by look-alike fix; (e) raw IP accepted; (f) callable by signed-in users | 025 failed each time, as expected; migration restored |
| 2026-11-22 | 7 | `npm run lint`, `npm run typecheck` | 0 problems / passed |
| 2026-11-22 | 7 | **GitHub Actions CI** on `staging` (commit `e795274`) | Passed |
| 2026-11-22 | 8 | `npm run test:db:parallel` before the fix (real PostgreSQL 17.12, one connection per caller) | 7 of 8 passed. **Bug found:** of 20 simultaneous copies of one submission, 15 got "too many requests" instead of the original reference |
| 2026-11-22 | 8 | Same command after migration `20261122230000`, 4 runs | 8/8 passed each time. Includes criterion 2 (20 parallel approvals, 1 bed left, 10 rounds: exactly 1 succeeded, 19 got no capacity) and criterion 3 (20 parallel submits, one reference) |
| 2026-11-22 | 8 | Mutation checks: (a) room-type lock removed; (b) request lock removed; (c) submission lock removed; (d) expiry waits instead of skipping | 3, 1, 1 and 3 tests failed, as expected; files restored |
| 2026-11-22 | 8 | Clean `npm ci`, `npm run typecheck`, `npm run lint`, `npm test`, `npm run build`, `npm run check:bundle`, `npm audit --omit=dev --audit-level=high` | Passed / passed / 0 problems / 410/410 / succeeded / clean / 0 vulnerabilities |
| 2026-11-22 | 8 | **GitHub Actions CI** on `staging` (commit `24d619c`) | Passed |
| 2026-11-22 | 9 | `npm test` (new `booking-email` unit tests: 22; new pgTAP 026 with 17 assertions) | First run: 432 passed, 1 timed out (`formatDay`, an existing test that took over 5 s under load; 8 of 8 passed alone). Given a longer timeout, then 3 full runs: 433/433 |
| 2026-11-22 | 9 | Mutation checks: (a) `residents.read` not required; (b) any student can read; (c) job function open to users; (d) HTML not escaped; (e) status guard removed; (f) header injection allowed | Tests failed each time, as expected; files restored |
| 2026-11-22 | 9 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `npm run test:db:parallel` | 0 problems / passed / succeeded / clean / 8/8 |
| 2026-11-22 | 9 | **GitHub Actions CI** on `staging` (commit `93e914e`) | Passed |
| 2026-11-22 | 10 | `npm test` (new `booking-actions` tests: 32) | 465/465 passed |
| 2026-11-22 | 10 | Mutation checks: (a) hostel taken from the form; (b) sign-in check removed; (c) retry emails again; (d) suspended hostel allowed; (e) raw database text shown | 1 test failed each time, as expected; file restored |
| 2026-11-22 | 10 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle` | 0 problems / passed / succeeded / clean |
| 2026-11-22 | 10 | **GitHub Actions CI** on `staging` (commits `26bb548`, `b4fa046`) | Passed |
| 2026-11-22 | 11 | `npm test` (new `booking-lookup` tests: 39) | 504/504 passed |
| 2026-11-22 | 11 | Mutation checks: (a) hostel from the form; (b) hash not keyed; (c) each IPv6 address counted alone; (d) short secret accepted; (e) forwarded header trusted off Vercel; (f) lookup without a client key; (g) found without a status | Tests failed each time, as expected; files restored |
| 2026-11-22 | 11 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle` | 0 problems / passed / succeeded / clean |
| 2026-11-23 | 11 | **GitHub Actions CI** on `staging` (commit `64806bd`) | Passed |
| 2026-11-23 | 12 | `npm test` (new `booking-review-actions` tests: 63) | 567/567 passed |
| 2026-11-23 | 12 | Mutation checks: (a) hostel check removed; (b) hostel filter removed; (c) cancel uses review permission; (d) permission check removed; (e) email failure hidden; (f) refused decision treated as done; (g) no-email warning removed | Tests failed each time, as expected; file restored |
| 2026-11-23 | 12 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle` | 0 problems / passed / succeeded / clean |
| 2026-11-23 | 13 | `npm test` (new `expire-holds` tests: 19; new pgTAP 027 with 9 assertions) | 587/587 passed |
| 2026-11-23 | 13 | Mutation checks: (a) route not authorised; (b) emails not via job path; (c) spins on locked rows; (d) time budget ignored; (e) failed run returns 200; (f) purge removes live buckets; (g) users can purge | Tests failed each time, as expected; files restored |
| 2026-11-23 | 13 | Live production server, `/api/cron/expire-holds`, no Supabase keys: no header, wrong secret, right secret | 401 / 401 / 500 `Job failed`, all `no-store`. The 500 is expected without a database; a successful run has **not** been exercised against a real database through this route |
| 2026-11-23 | 13 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle` | 0 problems / passed / succeeded / clean |
| 2026-11-23 | 13 | **GitHub Actions CI** on `staging` (commit `9a7d52e`) | Passed |
| 2026-11-23 | 14 | `npm test` (new pgTAP 028 with 14 assertions; `brand-style` tests) | 596/596 passed |
| 2026-11-23 | 14 | `npm run test:e2e:admin` (new `public-site` spec at 1280 px and 360 px against the local fake API, axe WCAG 2.2 AA on each page) | 30/30 passed |
| 2026-11-23 | 14 | Mutation checks: (a) deposit ignores the hostel rule; (b) offers skip the bookable filter; (c) unsafe colour accepted | Tests failed each time, as expected; files restored |
| 2026-11-23 | 14 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `CI=1 npx playwright test` | 0 problems / passed / succeeded / clean / 30/30 |
| 2026-11-23 | 14 | **GitHub Actions CI** on `staging` (commit `a588a09`) | Passed |
| 2026-11-23 | 15 | `npm test` (new pgTAP 029 with 8 assertions) | 597/597 passed |
| 2026-11-23 | 15 | `npm run test:e2e:admin` (new `booking` spec at 1280 px and 360 px: keyboard-only sign-in and booking, errors, double submit, repeat request, hostel rules, waitlist, suspended; axe WCAG 2.2 AA at each step) | 46/46 passed |
| 2026-11-23 | 15 | Mutation checks: (a) unpublished hostel exposed; (b) focus on the first error removed | Tests failed each time, as expected; files restored |
| 2026-11-23 | 15 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `CI=1 npx playwright test` | 0 problems / passed / succeeded / clean / 30/30 |
| 2026-11-23 | 15 | **GitHub Actions CI** on `staging` (commit `d0a43ce`) | Passed |
| 2026-11-23 | 16 | `npm test` (new `booking-status-copy` tests: 17) | 614/614 passed. The new tests first found a bug: an unexpected status such as `constructor` matched a built-in JavaScript property; fixed |
| 2026-11-23 | 16 | `npm run test:e2e:admin` (new `booking-status` spec at 1280 px and 360 px: keyboard use, statuses, uniform not-found, sixth attempt refused, other hostel, suspended hostel; axe WCAG 2.2 AA) | 64/64 passed |
| 2026-11-23 | 16 | Mutation checks: (a) unknown status not handled; (b) waitlist message implies a place; (c) focus on the result removed | Tests failed each time, as expected; files restored |
| 2026-11-23 | 16 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `CI=1 npx playwright test` | 0 problems / passed / succeeded / clean / 30/30 |
| 2026-11-23 | 16 | **GitHub Actions CI** on `staging` (commit `0c94aa5`) | Passed |
| 2026-11-23 | 17 | `npm test` (new `booking-review` tests: 35) | 649/649 passed |
| 2026-11-23 | 17 | `npm run test:e2e:admin` (new `reservations` spec at 1280 px and 360 px: queue, search, review, reject, approve, no capacity, extend, confirm, cancel, ended period, capacity table, roles; axe WCAG 2.2 AA) | 82/82 passed. **Found and fixed:** the phone staff menu stayed open after choosing a link and covered the page |
| 2026-11-23 | 17 | Mutation checks: (a) review buttons without permission; (b) cancel without permission; (c) approval after the period ended; (d) reject before review; (e) overdue hold shown as time left | Tests failed each time, as expected; file restored |
| 2026-11-23 | 17 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `CI=1 npx playwright test` | 0 problems / passed / succeeded / clean / 30/30 |
| 2026-11-23 | 17 | **GitHub Actions CI** on `staging` (commit `e587eee`) | Passed |
| 2026-11-23 | 18 | `npm run test:perf` before fixes (Lighthouse 13.6 mobile, simulated slow 4G, median of 3, local fake API with 150 ms delay) | LCP: Home 3818, Rooms 3521, Room 3849, Request 3522 ms failed; Policies 1756, Contact 771, Status 940 passed. Home score 74 |
| 2026-11-23 | 18 | `npm run test:perf` after fixes | **Fails.** LCP / score: Home 2963 / 93, Rooms 2998 / 94, Room details 2849 / 95, Policies 775 / 99, Contact 775 / 99, Booking status 984 / 99, Request a room 784 / 99. Every score ≥ 85; the three pages led by a photo are over 2500 ms |
| 2026-11-23 | 18 | `PERF_THROTTLING=devtools npm run test:perf` (slow 4G actually applied) | **Fails.** LCP 2412-2812 ms, scores 71-85. Only Policies is under 2500 ms; only Home reaches a score of 85 |
| 2026-11-23 | 18 | Temporary browser check with the cache on | A cached page kept old content, and a staff profile change cleared it at once |
| 2026-11-23 | 18 | `npm test`; `npm run test:db:parallel`; `npm run test:e2e:admin`; `CI=1 npx playwright test` | 652/652; 8/8; 82/82; 30/30 |
| 2026-11-23 | 18 | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle`, `npm audit --omit=dev --audit-level=high` | 0 problems / passed / succeeded / clean / 0 vulnerabilities |
| 2026-11-24 | 18 (rendering) | Probe of the production build after per-hostel rendering | Home, Room details, Policies, Contact and Booking status return `x-nextjs-cache: HIT` in 8-14 ms after the first visit, content in the HTML. Rooms and Request a room read the query, so they stream a stored shell (26-62 ms) |
| 2026-11-24 | 18 (rendering) | `npm run test:perf`, old lab setup (photos from a second origin, with the 150 ms database delay), median of 3 | **Fails.** LCP / score: Home 3064 / 84, Rooms 2893 / 86, Room details 2154 / 85, Policies 782 / 91, Contact 777 / 89, Booking status 786 / 91, Request a room 3428 / 81 |
| 2026-11-24 | 18 (rendering) | Same, after moving the booking page heading into the stored page | Request a room LCP 3428 → 775-793 ms |
| 2026-11-24 | 18 (rendering) | `npm run test:perf`, new lab setup (pages, photos and API on one origin as on Vercel; photos not delayed, database still 150 ms), median of 5 | **Fails on Home only.** LCP / score: Home 3099 / 93, Rooms 2441 / 97, Room details 2433 / 97, Policies 770 / 99, Contact 772 / 100, Booking status 775 / 99, Request a room 776 / 99 |
| 2026-11-24 | 18 (rendering) | `PERF_PHOTO_DELAY=1 npm run test:perf` (one origin, photos also delayed 150 ms), median of 5 | **Fails.** Home 2962 / 94, Rooms 3090 / 93, Room details 3037 / 94; the four text pages 774-775 / 99-100 |
| 2026-11-24 | 18 (rendering) | `PERF_THROTTLING=devtools npm run test:perf` (old lab setup) | **Fails on every page.** LCP 2752-8789 ms, scores 31-64. With 562 ms per round trip even a stored text page cannot paint in 2.5 s; recorded for information, criterion 6 names the simulated method |
| 2026-11-24 | 18 (rendering) | Experiment: Inter font not preloaded | No change (Home 3090 ms); reverted |
| 2026-11-24 | 18 (rendering) | `npm test`; `npm run test:db:parallel`; `npm run test:e2e:admin`; `npm run test:e2e` | 657/657; 8/8; 82/82; 30/30 |
| 2026-11-24 | 18 (rendering) | `npm run lint`, `npm run typecheck`, `npm run build`, `npm run check:bundle` | 0 problems / passed / succeeded / clean |

### Phase 3 acceptance criteria (IMPLEMENTATION_PLAN §2)
| # | Criterion | Status | Evidence |
|---|---|---|---|
| 1 | Submit a request at 360 px, keyboard only, screen reader labels, 0 serious axe violations | **Met locally** | `booking.spec.ts`. No real screen reader used; real Supabase Auth not exercised |
| 2 | 20 parallel approvals, 1 bed: exactly 1 reservation, 19 "no capacity" | **Met locally** | `npm run test:db:parallel` on real PostgreSQL 17, 10 rounds. Not in CI |
| 3 | Double-submit with one key returns the same reference | **Met locally** | Parallel test (20 submits), pgTAP 020, `booking.spec.ts` |
| 4 | Holds expire within one job interval and release capacity (controlled clock) | **Met at database level** | pgTAP 024, parallel tests. **No schedule is running** (Vercel Hobby), and the job route has not completed a run against a real database |
| 5 | Lookup is status only, needs reference + contact, is rate-limited | **Met locally** | pgTAP 025, unit tests, `booking-status.spec.ts`. Needs `LOG_REDACTION_SALT`; not run on Vercel |
| 6 | Public pages LCP < 2.5 s on simulated slow 4G, Lighthouse mobile ≥ 85 | **NOT MET (6 of 7)** | Scores 93-100 on all 7 pages. LCP under 2.5 s on 6 of 7 in the one-origin lab; Home about 3.1 s. Rooms and Room details are 2.43-2.44 s, close to the limit, and over it when photos are also delayed. Lab result only |

### Task 18 notes
- `npm run test:perf` (`scripts/check-public-performance.mjs`) measures seven public pages against the production build. Run `npm run build` first. Lighthouse 13.6.0 is a pinned dev dependency. CI does not run it. The script's limits: fake API, photos pre-sized to 750 px because the optimizer refuses local addresses, no CDN.
- **Improvements kept:** per-hostel public cache (`src/lib/server/tenant/public-cache.ts`, 60 seconds, cleared by staff changes); main photos load first; the ₵ symbol no longer forces an 84 KB font download; the footer no longer jumps while content streams.
- **Cache behaviour to know:** staff changes appear at once. A hold that expires through the job can take up to about a minute to change the public indicator. Bookings never rely on the cache: the database re-reads price, deposit and capacity.
- **Why photo pages remain slow:** the hostel is chosen from the request, so the first HTML is a generic shell and the photo address arrives in the streamed part, after the scripts have been queued. A real fix would put each hostel's main content in its first response (per-hostel static rendering), which is a larger change to routing and caching.

### Per-hostel rendering (2026-11-24, "Fix rendering now")
- The proxy rewrites public hostel pages to an internal path, `/site/live/{slug}/…` on a hostel domain and `/site/preview/{slug}/…` for `/sites/{slug}` on staging, and refuses `/site/…` asked for directly. Public pages read the hostel from that path (`src/lib/server/tenant/public-site.ts`, `getPublicSite`), so Next.js stores each hostel's pages after the first visit. The portal keeps the header check. ADR-0005 and SYSTEM_ARCHITECTURE §4 updated.
- Placeholder parameters (`_placeholder`, never a valid slug) let Next.js store real hostels' pages; the placeholder is always a 404. The public cache now has `stale` 300 s and `expire` 3600 s, because shorter values keep a cache out of stored pages. `revalidate` stays 60 s and staff changes still clear it at once.
- **Visible changes:** the room page title is now "Room details · {hostel}" (a title naming the room would stop the page being stored); room links no longer carry the chosen period, and the room page no longer highlights it. The booking page shows its heading and a short lead at once, then the form.
- **Lab change:** `npm run test:perf` now serves pages, photos and the fake API from one origin, as Vercel serves photos from `/_next/image`, and photos skip the database delay. `PERF_PHOTO_DELAY=1` keeps the stricter setup. Both results are recorded above.
- **Why Home is still slow:** the stored page arrives in about 10 ms, but the full-width hero photo paints after the page's scripts start, so Lighthouse's estimate counts the script work too. Not preloading the body font changed nothing.

### Open before Phase 3 sign-off (product owner)
- [ ] Criterion 6 for Home (about 3.1 s): measure on staging with the real image optimizer once the migrations are applied, or approve a design change for phones (for example the hero photo below the heading instead of behind it). Rooms and Room details are close to the limit too.
- [ ] Confirm the internal-path change to tenant resolution (ADR-0005 step 3-4): public pages trust the proxy's internal path for published content only.
- [ ] Apply the 8 pending migrations: `npm run db:bundle -- --since 20261122190000 --no-seed` (unless some are already applied).
- [ ] Vercel: `LOG_REDACTION_SALT`, `CRON_SECRET`; move to Pro and add the 15-minute hold-expiry schedule before the first paying hostel.
- [ ] D-1 root domain and D-9 email provider, then connect the email transport (`src/lib/server/email/send.ts`).
- [ ] Supabase: Magic Link template with `{{ .Token }}`, Invite user template, 60-second code interval, and the email rate limit after SMTP.
- [ ] Run the whole journey once on staging: request, email code, review, approve, confirm, lookup, hold expiry.
- [ ] Decide whether to add a cancellation email, and whether staff with voluntary MFA must also be enforced in the database. The second affects who can approve bookings with a password-only session.

### Task 17 notes
- `/t/{slug}/reservations`: tabs To review, Waitlist, Approved and Closed with counts, search by reference, 50 per page, oldest waiting request first. Requests whose period ended or booking window closed are flagged.
- `/t/{slug}/reservations/{id}`: booking, student, remaining beds, hold timer and only the decisions the state and the person's permissions allow. Opening a page changes nothing: "Start review" is a deliberate button, because a page load must not write and link prefetching could trigger it.
- The reject dialog says the student will see the reason. A `warning` from the action stays on screen until the page is left.
- Student contact details need `residents.read`. Gender and student ID number are **not shown** here; the resident profile comes in Phase 4.
- The Inventory capacity table now shows Reserved and Left, and marks a room type "Overbooked" when blocks leave fewer beds than live bookings.
- The extension limit now has its own message.
- The fake API proves the screens and actions work together, **not** RLS or the real RPCs. Those are covered by pgTAP 019-026 and `npm run test:db:parallel`. Nothing has run through these screens on hosted Supabase.

### Task 16 notes
- `/booking-status` on each hostel site, linked from the header ("Check status") and the booking confirmation. It stays available while a hostel is suspended (D-16) and is marked `noindex`.
- `src/lib/booking-status-copy.ts` holds the student wording for each status, reusing the shared labels. Statuses that hold no place say so.
- The reference is never put in a URL. A failed lookup removes the previous result from the screen.
- **Acceptance criterion 5:** met at database level (pgTAP 025), in the action (unit tests) and through the page against the fake API. Not yet run on Vercel with the real forwarded IP or against hosted Supabase. All local browser traffic shares one rate-limit bucket.

### Task 15 notes
- `/book?room=&period=`: not signed in, the student verifies their email with the existing 6-digit code form and returns to the same room and period. Signed in, they get `src/components/site/booking-form.tsx`. Only known rooms and periods reach the form or the return link.
- The form keeps one idempotency key for its lifetime, keeps typed values on error, moves focus to the first problem, and moves focus to the confirmation heading on success. The reference is always shown, with a clear notice when no email went out.
- Migration `20261123120000_add_booking_form_rules.sql`: `public.booking_form_rules(tenant)` returns only whether a student ID and gender are required. `submit_booking_request` still enforces both.
- Room pages now have "Request this room", or "Join the waitlist" when full. A full room still accepts a request, which takes no capacity; staff decide whether to waitlist it.
- **Acceptance criterion 1:** met locally with Playwright and axe at 360 px, keyboard only, with 0 axe violations. **No real screen reader (NVDA, TalkBack) was used**; labels and live regions are checked only through the accessibility tree. A manual pass belongs in the Phase 7 audit.
- The email code, session and submission here run against the local fake API, not real Supabase Auth. Student sign-in on staging still needs the Magic Link template (`{{ .Token }}`).
- The confirmation page has no status link until task 16.

### Task 14 notes
- Public pages under `/sites/[slug]`: home, `/rooms` (period choice by link, no JavaScript needed), `/rooms/[roomSlug]`, `/policies`, `/contact`. Hostel logo, main photo and colours now show. House rules and terms are plain text, escaped by React.
- Migration `20261123110000_add_public_room_offers.sql`: `public.room_type_public_offers(tenant)` returns period, price, the deposit a request would be quoted, and Available / Limited / Full. `tenant_settings` stays private, and no bed count is exposed.
- `next.config.ts`: the image optimizer accepts only this project's `tenant-public` bucket, taken from `NEXT_PUBLIC_SUPABASE_URL` at build time. **Real image optimization is untested:** the local API is HTTP, so tests load images directly. Vercel Hobby also has a monthly image-optimization allowance.
- The room page has no booking button yet (task 15); it links to Contact.
- Pages render on request with no shared cache. Task 18 measures performance (criterion 6) and decides whether per-hostel caching is needed.
- An unknown room shows the 404 page; because these pages stream, its HTTP status has not been checked and may be 200.
- The fake API does not prove RLS on the public queries; the real rules are covered by pgTAP 009 and 021 and 028.

### Task 13 notes
- `src/app/api/cron/expire-holds/` (`route.ts`, `job.ts`), inside the existing cron service-role allow-list. Needs `Authorization: Bearer <CRON_SECRET>` and returns counts only.
- Runs up to 10 batches of 100, starts no new batch after 40 seconds, and stops if due rows are locked by staff. Remaining holds wait for the next run. Emails go 5 at a time. A failed run returns 500 so a scheduler can see it.
- Migration `20261123100000_add_rate_limit_cleanup.sql`: `public.purge_expired_rate_limits()`, service role only, removes buckets over a day old.
- An email that fails is not retried until the Phase 6 outbox.
- **No `vercel.json` was added** (the product owner manages Vercel). The project is on **Vercel Hobby** (product owner, 2026-11-23), so the approved 15-minute schedule cannot run and a daily run is the most it allows. See DEPLOYMENT_AND_OPERATIONS §3b. Acceptance criterion 4 is met at database level (pgTAP 024); the real schedule is not running.
- [ ] **Product owner:** decide whether to add a daily schedule while on Hobby. Move to Vercel Pro and the 15-minute schedule before the first paying hostel goes live.

### Task 12 notes
- `src/lib/server/actions/booking-review-actions.ts`: `startBookingReview`, `approveBooking`, `rejectBooking`, `waitlistBooking`, `cancelBooking`, `extendBookingHold`, `confirmBookingHold`. Bind the slug in the page. Each repeats host, session + MFA, membership and permission checks, then uses the staff member's session.
- **Cross-hostel guard:** the RPCs accept any hostel where the caller holds the permission, so someone working at two hostels could otherwise act on hostel B from hostel A's URL. Each action first confirms through RLS that the record belongs to the hostel in the URL. This read needs `bookings.read`, so a custom set with `bookings.review` alone gets "no longer exists".
- Approve, reject and waitlist email the student. If the email does not go out, the decision stands and the action returns a `warning`. Until D-9 every one of these shows that warning.
- **Cancel, extend and confirm have no email template** (not in the approved list), so they always warn staff to tell the student directly. Task 17 must show `warning` prominently.

### Task 11 notes
- `src/lib/server/booking-lookup/` (already on the service-role allow-list) and `src/lib/server/actions/booking-lookup-actions.ts` (`lookupBookingStatus`). The action does not import the service-role client. The hostel comes from `getSiteTenant`.
- The visitor key is an HMAC-SHA-256 of the IP with `LOG_REDACTION_SALT`. A whole IPv6 /64 counts as one visitor, because one customer usually controls it. `x-forwarded-for` is trusted only on Vercel, which sets it.
- **Fails closed:** with no secret (16+ characters), or no client address on Vercel, no lookup runs and the page says it is unavailable.
- [ ] **Product owner, Vercel:** set `LOG_REDACTION_SALT` (server only, different per environment) and redeploy. Booking lookup is unavailable on staging until then.
- **Not verified on Vercel or hosted Supabase:** the real forwarded header and the real RPC call. Unit tests use mocks; the RPC itself is covered by pgTAP 025.

### Task 10 notes
- `src/lib/validation/booking.ts` and `src/lib/server/actions/booking-actions.ts` (`submitBookingRequest`). The hostel comes from `getSiteTenant`, never the form. The RPC runs with the student's session.
- Returns the reference, plus `emailSent: false` when the booking is saved but the email did not go out (always the case until D-9). A retry returns the same reference and does not email again. Task 15 must show the reference whatever the email result.
- Blocked, unverified and unavailable all get the same message. Only known RPC messages are mapped to form fields; raw database text is never shown.
- **Decision, sign-in code limit (product owner, in chat, 2026-11-22, "Use Supabase limits"):** no app-level counter. It would need a new service-role module or a public RPC that lets anyone use up a student's limit, and the public anon key can call Supabase Auth directly and skip it anyway. SECURITY_THREAT_MODEL §5 replaces "5 per hour per email" with Supabase's limits.
- [ ] **Product owner, Supabase dashboard:** 60 seconds between codes now; project email rate limit of 100 per hour once custom SMTP is set up (DEPLOYMENT_AND_OPERATIONS §3a). These settings have not been checked on the hosted project.

### Task 9 notes
- `src/lib/server/email/`: `send.ts` (provider-neutral transport and header safety), `booking-templates.ts` (text and escaped HTML for submitted, approved, rejected, waitlisted, lapsed), `booking-email.ts` (`sendBookingEmail`, never throws, returns `sent`, `not_configured` or `failed`).
- **No real email can be sent yet.** `getEmailTransport()` returns null until D-9 picks a provider; that choice then needs one transport function, `EMAIL_PROVIDER_API_KEY` and `EMAIL_FROM_DOMAIN`. Task 12 must warn staff on anything other than `sent`.
- Sender: `bookings@<EMAIL_FROM_DOMAIN>` with the hostel name as display name and reply-to set to the hostel's address (DEPLOYMENT_AND_OPERATIONS §3).
- Migration `20261122240000_add_booking_email_details.sql`. `booking_email_details` runs with the caller's session: the student, or staff with both `bookings.read` and `residents.read`. **A custom permission set with `bookings.review` but no `residents.read` cannot trigger the email, so staff get the warning.** This avoids widening the service-role allow-list. `booking_email_details_for_job` is service role only, for the expiry job.
- A rejection email includes the reason staff type, so task 17 must tell staff the student will see it.
- Emails are sent after commit with no retry; retries come with the Phase 6 outbox. Hold reminders (48 h and 12 h) also wait for Phase 6.
- The intermittent full-run failure from task 6 was not captured, so it cannot be confirmed as this same `formatDay` timeout.

### Task 8 notes
- `tests/concurrency/booking-races.test.ts` runs every migration on a temporary real PostgreSQL 17 and gives each caller its own connection, with the same role and JWT claims PostgREST uses. It covers last-bed approvals, overlapping periods, one request approved 20 times, parallel double-submit, parallel expiry, `SKIP LOCKED`, confirm against expiry, and mixed staff work with no deadlocks.
- `embedded-postgres` 17.12.0-beta.19 is a pinned dev-only dependency (approved 2026-11-22). The package line is published only as "beta". It supplies PostgreSQL binaries and is not in the production bundle.
- On Windows the test starts the server through `pg_ctl`, because `postgres.exe` refuses to run from an administrator account and `pg_ctl` drops to a restricted token.
- **Run manually:** `npm run test:db:parallel`. CI does not run it, because the workflow is left unchanged (product owner, 2026-11-22).
- This uses a local PostgreSQL with the Supabase shim, not the hosted project.
- `npm ci --dry-run` deleted `node_modules` in this worktree during the task. Do not use it; a real `npm ci` restored it and all checks were rerun.
- The main checkout's `node_modules` still has `next` 16.4.3, older than the 16.4.6 in `package.json`; run `npm ci` there before building or running the app from it.

### Task 7 notes
- Migration `20261122220000_add_booking_lookup.sql`: `public.lookup_booking(tenant, reference, contact, client_key)`, service role only, for `src/lib/server/booking-lookup` (task 11). The tenant must come from host resolution, never from the form.
- Returns only `outcome` (`found`, `not_found`, `rate_limited`) and `booking_status`. Wrong reference, wrong contact and unavailable hostel look identical. Decision reasons, names, prices and dates are never returned.
- `booking_status` is the request status, except `confirmed` (confirmed reservation) and `checked_in` (fulfilled reservation).
- `client_key` must be a SHA-256 hex digest, so the rate-limit table cannot hold a raw IP. **Task 11 must hash the IP with a server-side secret**, because a plain hash of an IPv4 address is easy to reverse.
- Limit: 5 per 15 minutes per visitor, counting failures. **Students sharing campus Wi-Fi or a mobile network may share one IP and hit it together**; watch this during staging and UAT.
- Look-alike characters (O, I, L) are forgiven in the code part of a reference, not in the hostel prefix.
- `private.rate_limits` has one row per key and nothing removes old rows yet; task 13 should clean up expired buckets.

### Task 6 notes
- Migration `20261122200000_add_expire_reservations.sql`: `public.expire_reservations(limit)`, service role only, for the job in task 13. `app.expire_reservations(now, limit)` takes the clock so tests can control it. Returns counts, whether more may be waiting, and request ids for student emails.
- Locks follow request → reservation with `SKIP LOCKED`, so it cannot deadlock with staff actions. Real parallel behaviour is checked in task 8.
- Suspended hostels are skipped, so a student does not lose a hold while staff are locked out. Such a hold lapses on the first run after the hostel is restored unless staff extend it first.
- **Product owner decision (in chat, 2026-11-22, "Keep for staff"):** requests are not expired when `booking_closes_at` passes. Closing the window only stops new submissions; staff clear the queue by approving, waitlisting or rejecting. Migration `20261122210000` replaces the first version of the job, and BOOKING_AND_PAYMENT_FLOWS §2.1 is updated. The `expired` request status stays allowed but nothing sets it.
- After a period has ended a request can no longer be approved, so staff should reject what is left. Task 17 should make old unreviewed requests easy to find.
- Not here yet: in-flight payment grace (5b), invoice void (5a), allocation cancel (Phase 4), waitlist notification (task 9 onward).

### Task 5 notes
- Migration `20261122190000_add_booking_staff_decisions.sql`: `start_booking_review`, `reject_booking_request`, `waitlist_booking_request`, `confirm_reservation` and `extend_hold` need `bookings.review`; `cancel_booking_request` needs `bookings.cancel`. Errors: 42501, 22023 invalid input, 55000 wrong state, `AS409` no capacity.
- Transitions follow BOOKING_AND_PAYMENT_FLOWS §2 exactly: **a submitted request must be opened for review (or waitlisted) before it can be rejected**, so the review screen (task 17) must call `start_booking_review` when a request is opened.
- Reasons are required for reject, cancel, extend and confirm, and are written to the audit log.
- An extension adds to the current expiry, up to the hostel's hold duration. An overdue hold restarts from now, and extending or confirming it is refused if its bed has gone to someone else.
- Staff cancellation covers approved bookings only. Student withdrawal and cancellation come with the portal (Phase 4); refund evaluation with Phase 5a. A student who changes their mind before approval must ask the hostel until then, and **staff can reject that request with a reason**.

### Task 4 notes
- Migration `20261122180000_add_approve_booking_request.sql`: `public.approve_booking_request(request_id)`, needs `bookings.review`. Errors: 42501 not allowed (also unknown ids), 55000 wrong state, `AS409` no capacity.
- Permission is checked before any lock. Locks: request, then room type (ADR-0003). Availability is read in a later statement, so it sees holds committed by the approval that went first.
- **Not yet proven:** PGlite has one connection, so these tests run approvals one after another. Acceptance criterion 2 (20 parallel approvals, exactly 1 succeeds) is task 8 on real Postgres.
- Additions within the design: a blocked student or a period that has ended or is archived cannot be approved.
- No invoice (Phase 5a) and no email yet (task 9).

### Task 3 notes
- Migration `20261122170000_add_room_type_availability.sql`. `app.room_type_availability` is the single implementation for the approval RPC (task 4). `public.room_type_availability` gives staff exact figures (inventory or `bookings.read`). `public.room_type_availability_indicators` is public and returns only `available`, `limited` (3 or fewer) or `full`.
- Reserved beds = the most live reservations on any one day of the period, across all overlapping periods of that room type. Two non-overlapping semesters can share a bed; neither can be sold on top of a full academic year.
- Live = confirmed, fulfilled, or held and not past `hold_expires_at`. An overdue hold stops counting immediately, so **extending a hold (task 5) must refuse or re-check capacity once it is overdue**.
- The indicator lists only what a student can request now: published hostel and room type, open period inside its booking window, price set.
- The Inventory capacity table still shows sellable beds before reservations; task 17 should show reserved and remaining beds using the staff function.

### Task 2 notes
- Migration `20261122160000_add_submit_booking_request.sql`: `public.submit_booking_request` (signed-in users only), `app.quote_deposit`, `app.generate_booking_reference`. Errors: 42501 not allowed, 22023 invalid choice, 23505 already has a live request, `AS429` too many requests.
- A retry with the same key returns the original reference, including in a parallel race, and does not use up the limit of 5 per hour. The parallel path is exercised for real only in task 8, because PGlite has one connection.
- Gender is stored only for hostels that enforce gendered rooms (D-14).
- Booking rules screen: "Fixed" no longer asks for an amount and points to Inventory, Prices. **A hostel on "Fixed" with a GH₵ 0 deposit on a price quotes no deposit**, so prices must be checked during onboarding.
- Staff-created walk-in requests (`bookings.create_on_behalf`) are not in this RPC or in the Phase 3 task list.

### Task 1 notes
- Migration `20261122150000_create_booking_workflow.sql`. API roles can only read these tables; all writes come through RPCs in later tasks.
- A reservation's foreign key includes the request's room type and period, so a hold cannot differ from its request.
- Parent keys use NO ACTION instead of RESTRICT: a period, room type or resident with bookings cannot be deleted, but deleting a whole hostel still cascades.
- `reservations_live_idx` includes `fulfilled` (DATABASE_DESIGN lists held and confirmed) because the capacity rule in BOOKING_AND_PAYMENT_FLOWS §3 counts it. `released` is kept from DATABASE_DESIGN although the state diagram does not use it.
- `app.redact_for_audit` now masks `student_note` and drops `idempotency_key`.
- `decision_reason` is readable by the student through their own row, so the review screen (task 17) must say so.
- Hosted dev: applied 2026-11-22 (see "Last migration applied").

## Phase 4: Student portal & Bed allocation (started 2026-12-03)

Build order: database (migrations + RLS + pgTAP) → server → UI, one task at a time, stopping after each for "Continue to task N". Phases 2 and 3 remain not signed off; their open items above still apply. Acceptance criteria: IMPLEMENTATION_PLAN §2, Phase 4.

### Tasks
- [x] 1. Allocation tables: `bed_allocations` (EXCLUDE on bed + stay; one live allocation per reservation), `check_events`; read-only RLS, audit, pgTAP — done locally (2026-12-03); migration `20261203100000` **not yet applied on hosted dev**
- [x] 2. `assign_bed` and `release_bed` RPCs: reservation and bed locks; bed active, same room type (or override with reason), gender policy (D-14), no block, `require_payment_before_allocation` — done locally (2026-12-03); migration `20261203110000` **not yet applied on hosted dev**
- [x] 3. `move_bed` RPC: atomic, both beds locked in id order; never 0 or 2 live allocations (criterion 2) — done locally (2026-12-03); migration `20261203120000` **not yet applied on hosted dev**
- [x] 4. `block_bed` / `release_bed_block` RPCs replacing direct `bed_blocks` writes; refuse a block over a live allocation (criterion 3); inventory actions use the RPCs — done locally (2026-12-03); migration `20261203130000` **not yet applied on hosted dev**; admin E2E rerun with the task 11 screens
- [x] 5. Allocations follow bookings: cancel / expire / reject also cancel the live allocation (new migration; no applied migration edited) — done locally (2026-12-03); migration `20261203140000` **not yet applied on hosted dev**
- [x] 6. 20 parallel `assign_bed` calls on real Postgres (`test:db:parallel`); direct insert rejected with 23P01 (criterion 1) — done locally (2026-12-03), no migration; not in CI (as Phase 3 task 8)
- [x] 7. Check-in, check-out and no-show RPCs: checklist (ID sighted), payment-threshold guard (stub), audited hostel_admin override, no-show from 7 days after period start (D-5) — done locally (2026-12-03); migration `20261203150000` **not yet applied on hosted dev**
- [x] 8. Student self-service RPCs: own profile and emergency contact (limited columns); "my stay" read (booking, bed label, check-in info) — done locally (2026-12-03); migration `20261203160000` **not yet applied on hosted dev**
- [x] 9. Announcements: table, RLS, publish/expire RPC, pgTAP — done locally (2026-12-15); migration `20261203170000` **not yet applied on hosted dev**
- [x] 10. Server actions for tasks 2–9 (permission checks, error mapping) — done locally (2026-12-15), no migration
- [x] 11. Staff bed map: assign, move, release, block — done locally (2026-12-15), no migration
- [x] 12. Resident directory and profile (sensitive fields with `residents.read_sensitive` only) — done locally (2026-12-15); migration `20261203180000` **not yet applied on hosted dev**
- [x] 13. Check-in / check-out screen with checklist and override dialog — done locally (2026-12-15), no migration
- [x] 14. Staff announcements screen — done locally (2026-12-15), no migration
- [x] 15. Student portal: overview timeline, booking details, profile and emergency contact, check-in info, announcements — done locally (2026-12-15), no migration
- [x] 16. E2E, accessibility and IDOR review (Playwright + axe at 360 and 1280 px; swapped-ID tests, criterion 4); acceptance review — done locally (2026-12-15); hosted sign-off still open
- [x] 17. Motion system (product owner brief, in chat, 2026-12-03; design in UI_UX_DESIGN_SYSTEM §4a): tokens, reveals, room-card stagger, photo zoom, view transitions, form and button feedback, skeleton shimmer, overlay timing, success states, hero text panel; reduced motion; the LCP element never animates. CSS only, no new dependency. Built with the `frontend-design` skill (the brief's "Motion Design" and "UI UX Pro Max" skills are not installed). Record `npm run test:perf` before and after. Placed after task 16 because no earlier Phase 4 task builds the public pages it changes; screens built in tasks 11-15 use the same tokens from the start — done locally (2026-12-15), no migration, no new dependency

### Phase 4 decisions (product owner approved the plan with these defaults, in chat, 2026-12-03)
- P4-A Payment threshold before Phase 5a: a `confirmed` reservation counts as threshold met (`paid_percent` is a stub that 5a replaces). The override path is still built and tested (criterion 5).
- P4-B Check-in override: `hostel_admin` only, reason required, audited.
- P4-C Bed assignment allowed from `held`, unless `require_payment_before_allocation` is set.
- P4-D No-show: staff mark it from 7 days after the period start (D-5); reservation and allocation cancelled; no refund logic until 5a.
- P4-E Resident status: `applicant` → `active` at check-in → `former` at check-out (when no other live stay).
- P4-F Announcements: audiences `all_residents` and `period:<id>` only; plain-text body in column `body` (deviates from `body_md` in DATABASE_DESIGN, approved).
- P4-G Bed map: mobile-first list grouped by room with per-bed actions; no drag-and-drop grid.
- P4-H No new student emails in Phase 4 (allocation and check-in emails come with Phase 6).

### Migrations to apply (product owner)
- Phase 3's 8 pending migrations first (see "Open before Phase 3 sign-off").
- Phase 4 migrations are listed per task as they land.
- Task 9: `20261203170000_create_announcements.sql` (after tasks 1-8's `20261203100000` to `20261203160000`).
- Task 12: `20261203180000_add_staff_resident_rpcs.sql`.

### Test results
| Date | Task | Command | Result |
|---|---|---|---|
| 2026-12-03 | 1 | `npm run test:db` | 34/35 before updating `001_schema_security` (its table count went from 20 to 22, as expected); after the update `001` and `030_bed_allocation_tables` (28/28) pass |
| 2026-12-03 | 2 | `031_assign_and_release_bed` (PGlite) | 27/27 passed |
| 2026-12-03 | 3 | `032_move_bed` (PGlite) | 20/20 passed. Includes criterion 2: a refused move and a successful move both leave exactly one live allocation |
| 2026-12-03 | 4 | `npm run test:db` | 38/38 passed (4 files), including `033_bed_block_rpcs` (16/16, criterion 3) and `010`/`018` updated to block beds through the RPC |
| 2026-12-03 | 4 | `npx vitest run tests/unit/inventory-actions.test.ts` | 22/22 passed (block, overcommit warning, AS409 refusal, release, already released) |
| 2026-12-03 | 5 | `034_allocations_follow_bookings`, `023_booking_staff_decisions`, `024_expire_reservations` (PGlite) | 3/3 files passed; 034 10/10 |
| 2026-12-03 | 6 | `npm run test:db:parallel` (PostgreSQL 17, embedded) | 13/13 passed: Phase 3's 8 plus 5 new. Criterion 1: 20 parallel `assign_bed` for one bed, 10 rounds, exactly 1 allocation and 19 AS409 each round; a direct insert is rejected with 23P01; 20 parallel direct inserts as the table owner leave 1 allocation (19 × 23P01). Criterion 2: 20 parallel moves, 5 rounds, 1 succeeds, 19 × 55000, and an observer never saw a count other than 1. Criterion 3: `block_bed` vs `assign_bed` on one bed, 10 rounds, exactly one wins |
| 2026-12-03 | 7 | `035_check_in_out` (PGlite) | 30/30 passed. Criterion 5: an unpaid hold is refused (AS402), front desk cannot override, the hostel admin can with a reason, which is kept on the event and audited as `checkin.override` |
| 2026-12-03 | 8 | `036_student_self_service` (PGlite) | 18/18 passed (own stays only, swapped tenant, no direct update, field rules, audit masking) |
| 2026-12-15 | 9 | `001_schema_security`, `037_announcements` (PGlite) | 2/2 files passed; 037 20/20 (staff write, period audience, drafts and expired notices hidden from students, other hostel's notices hidden, delete only drafts, audit) |
| 2026-12-15 | 5-9 | `npm run test:db` | 42/42 passed (4 files) |
| 2026-12-15 | 10 | `npx vitest run tests/unit/allocation-actions.test.ts` | 21/21 passed. ESLint clean on the new files. `tsc --noEmit`: no errors in them (the only other errors are Next's generated `PageProps` types, which need a build, and `embedded-postgres` missing from this worktree's `node_modules`) |
| 2026-12-15 | 11 | `npx vitest run tests/unit/bed-map.test.ts tests/unit/inventory-display.test.ts` | 21/21 passed. `next typegen` then `tsc --noEmit`: no errors outside `booking-races.test.ts` (`embedded-postgres` not installed in this worktree). ESLint clean. Browser E2E and axe for this screen run in task 16 |
| 2026-12-15 | 12 | `038_staff_resident_rpcs` (PGlite) | 22/22 passed (front desk and another hostel's admin refused with the same error as an unknown id; sensitive edits need `residents.read_sensitive`; block, repeat block, unblock to the right status; audited) |
| 2026-12-15 | 9-12 | `npm run test:db` | 43/43 passed (4 files) |
| 2026-12-15 | 12 | `npx vitest run tests/unit/allocation-actions.test.ts tests/unit/bed-map.test.ts tests/unit/inventory-display.test.ts` | 48/48 passed. `tsc` and ESLint clean as in task 11 |
| 2026-12-15 | 13 | `npx vitest run tests/unit/check-in.test.ts` | 4/4 passed (arrivals within 7 days, no-show from day 7, leaving soonest first). `tsc` and ESLint clean |
| 2026-12-15 | 14 | `npx vitest run tests/unit/announcements.test.ts` | 4/4 passed. `tsc` and ESLint clean |
| 2026-12-15 | 15 | `npx vitest run tests/unit/portal.test.ts` | 6/6 passed (timeline from request to check-out, where a booking stopped, which booking is current). `tsc` and ESLint clean |
| 2026-12-15 | 16 | `npm run build` then `npm run test:e2e:admin` (whole suite, 1280 and 360 px) | 82 passed, 2 failed, 10 not run. Every Phase 1-3 test passed. The 2 failures were the new bed map test: the success message lived in the dialog, which unmounts when the booking leaves "Waiting for a bed", so the 10 serial Phase 4 tests after it did not run. Fixed by announcing success as a toast |
| 2026-12-15 | 16 | `npm run build` then `npm run test:e2e:admin -- tests/e2e-admin/phase4.spec.ts` | 12/12 passed (6 tests × 2 viewports), axe clean on every Phase 4 screen and dialog checked, no sideways scrolling at 360 px |
| 2026-12-15 | 16 | `npx tsc --noEmit`, `npm run lint` | Both clean, with `node_modules` reinstalled in the worktree. **Found:** CI on `staging` had failed at the type check since task 8 (runs 47051104696 to 49590283057) on two implicit `any` parameters in the task 6 race test, so CI's later steps did not run there. Fixed in `99b1b59` |
| 2026-12-15 | 17 | `npm run test:perf` **before** motion (code at `eb0c301`, clean `.next` build, nothing else running) | LCP ms / score: Home 3030 / 93 FAIL, Rooms 2366 / 98, Room details 2444 / 95, Policies 770 / 100, Contact 2284 / 98, Booking status 772 / 99, Request a room 777 / 99. An earlier before run on a stale build: Home 3216 / 85 FAIL, Rooms 2251 / 92, Room details 2233 / 89, text pages 779-789 / 91-93 |
| 2026-12-15 | 17 | `npm run test:perf` **after** motion (`8af8d9f`, clean `.next` build, nothing else running) | Home 2521 / 93 FAIL, Rooms 2445 / 95, Room details 2233 / 97, Policies 777 / 99, Contact 775 / 98, Booking status 773 / 99, Request a room 778 / 99. Two earlier after runs, on stale builds: Home 3248 / 87 and 3117 / 86 FAIL; Rooms 2384 / 91 and 2385 / 87; Room details 2379 / 90 and 2301 / 90. Differences between before and after sit inside the run-to-run spread (Home ranges 2521-3248 across all runs; Rooms 2251-2445). Motion did not cause a regression that can be measured here. Home still fails criterion 6 (LCP), as it did before motion; scores stay ≥ 85 on every page |
| 2026-12-15 | 17 | `npm run test:e2e:admin` (full suite, clean build) | 100/100 passed (8.3 min), including 3 new motion tests at 1280 and 360 px: the LCP heading and photo paint at opacity 1 with no animation; the first room card never animates and is clickable at once; later cards reveal by movement only (opacity stays 1, so axe colour-contrast passes); with reduced motion nothing runs longer than 120 ms. An earlier run failed axe colour-contrast on a half-faded card, so reveals were changed to transform only (`8af8d9f`) |

### Task 1 notes
- Migration `20261203100000_create_bed_allocations.sql`. API roles can only read; writes come through RPCs. `bed_allocations_no_double_booking` (EXCLUDE on bed + stay where assigned/occupied) and a partial unique index (one live allocation per reservation).
- Added beyond DATABASE_DESIGN: `override_reason` (room-type override, task 2), `moved_from_id` (move history, task 3), `ended_at`; `check_events.override_reason` (check-in override, task 7).
- `check_events` is append-only (trigger), except when the whole hostel is deleted. Residents see their own `check_in`/`check_out` only; staff need `checkin.manage`. Allocations: `allocations.read` or `checkin.manage` (front desk needs the bed at check-in).
- **Finding (pre-existing, not fixed):** deleting a hostel that has rooms fails, because `rooms_room_type_fk` is ON DELETE RESTRICT and fires before the cascade from `tenants` removes the rooms. Offboarding (DATABASE_DESIGN §7) must delete rooms first, or a later migration should change that key to NO ACTION.

### Task 2 notes
- Migration `20261203110000_add_assign_and_release_bed.sql`: `public.assign_bed(reservation, bed, override_reason?)`, `public.release_bed(allocation, reason)`, helpers `app.period_stay` and `app.check_bed_assignable` (shared with `move_bed`). Permission `allocations.manage` (hostel admin; no system staff set has it).
- Errors: 42501 not allowed, 22023 invalid input (reason, room-type override), 55000 state (hold run out, already has a bed, bed not in use, gender), AS409 bed taken or blocked. The EXCLUDE constraint (23P01) stays the final guard.
- The stay is the whole booking period. A bed in another room type needs an override reason (3-500 characters), kept in `override_reason`. Gender is checked only when the hostel enforces it (D-14); a student with no recorded gender cannot get a bed in a gendered room.
- An occupied allocation cannot be released; it ends with check-out (task 7). No new audit actions: the allocation row is audited by its trigger.

### Task 3 notes
- Migration `20261203120000_add_move_bed.sql`: `public.move_bed(allocation, new_bed, reason)`. Before arrival the old allocation is cancelled and the new one covers the same stay. After arrival the old one is vacated with its stay cut at today, and the new one is occupied from today with the original check-in time.
- The new allocation links back through `moved_from_id`; a move to another room type keeps the reason as its override.

### Task 4 notes
- Migration `20261203130000_add_bed_block_rpcs.sql`: `public.block_bed(bed, starts_on, ends_on, reason)` returns `(block_id, overcommitted)`; `public.release_bed_block(block)`. Permission stays `inventory.manage`, as in Phase 2.
- **Direct `bed_blocks` insert and update grants and policies are withdrawn**, so a block can no longer skip the allocation check. Phase 2 tests `010` and `018` now block beds through the RPC.
- The bed row is locked as in `assign_bed`; a block over a live allocation is refused with AS409 (move the student first). A block that leaves fewer sellable beds than live reservations is allowed, with a warning on screen (`overcommitted`).
- `src/lib/db-errors.ts` now maps 55000 (state) and AS409 (conflict) to staff messages. The fake Supabase for admin E2E has `block_bed` and `release_bed_block`.

### Task 5 notes
- Migration `20261203140000_end_allocations_with_reservations.sql`: one trigger on `reservations` (held/confirmed → expired/cancelled/released) cancels the assigned allocation with "Hold expired", "Booking cancelled" or "Reservation released". **Deviation from the plan's wording:** a trigger instead of replacing `cancel_booking_request` and `app.expire_reservations`, so every present and future path is covered without copying those functions. Reject needs nothing (no reservation exists yet).
- If a student has checked in, ending the reservation is refused (55000). This cannot happen through today's RPCs (check-in makes the reservation `fulfilled`).
- An overdue hold keeps its allocation until the expiry job runs (daily on Vercel Hobby), so that bed stays taken until then. `assign_bed` already refuses a bed for the overdue hold itself.

### Task 6 notes
- Five tests added to `tests/concurrency/booking-races.test.ts`. `embedded-postgres` (already a pinned dev dependency) was missing from this worktree's `node_modules`; installed with `npm install --no-save`, so `package.json` and the lockfile are unchanged.

### Task 7 notes
- Migration `20261203150000_add_check_in_out.sql`: `public.check_in(allocation, checklist, notes?, override_reason?)`, `public.check_out(allocation, checklist, notes?, damage_minor?)`, `public.mark_no_show(allocation, notes?)`; permission `checkin.manage` (front desk, manager, hostel admin).
- Guard: allocation `assigned`; checklist `id_sighted = true`; booking `held` (not overdue) or `confirmed`; `app.reservation_paid_percent` (stub for P4-A: confirmed = 100 %, otherwise 0 %) ≥ `min_paid_percent_for_checkin`. Below it: AS402, unless a hostel admin gives a 3-500 character reason (P4-B), which is saved on the check event and in an extra `checkin.override` audit entry. **Phase 5a must replace the stub** with invoice payments.
- Check-in: allocation `occupied`, reservation `fulfilled` (confirmation time set if it was overridden from a hold), resident `active`. Check-out: allocation `vacated`, resident `former` once no other stay is live, optional damage amount on the event.
- No-show (D-5, P4-D): from 7 days after the stay starts; allocation cancelled "No-show", reservation and request cancelled "No-show"; no refund logic until 5a. Key handover is part of the checklist (no separate key RPC).
- New error code **AS402** (payment threshold not met).

### Task 8 notes
- Migration `20261203160000_add_student_self_service.sql`: `public.my_stays(tenant)` (SECURITY DEFINER; the caller's own requests with hold, room and bed, never by id from the caller) and `public.update_my_resident_profile(tenant, phone, institution, programme, level, emergency name, phone, relationship)` (rate limit 20 per hour, AS429).
- Students cannot change their name, email, gender or student ID number (staff do, with `residents.manage`, task 12). Check-in information comes from the hostel's public profile (address, directions, contact, policies), so no new table.

### Task 9 notes
- Migration `20261203170000_create_announcements.sql`: table `announcements` and helper `app.is_current_resident(tenant, period)` (a live reservation, held, confirmed or fulfilled, in a period that has not ended).
- Students read published, unexpired notices for all residents or their own period. Staff with `announcements.manage` write directly through RLS (a column-limited grant), so there is no publish RPC: publishing sets `published_at`, withdrawing sets `expires_at`, and only drafts can be deleted. Every change is audited.
- Deviations from DATABASE_DESIGN (P4-F, approved 2026-12-03): the column is `body` (plain text), not `body_md`; the audience is `all_residents` or `period` with a `booking_period_id` foreign key, rather than a `period:<id>` string, so a deleted period cannot leave a dangling audience.

### Task 10 notes
- `src/lib/server/actions/allocation-actions.ts`: assign, move and release a bed (`allocations.manage`); check in, check out and no-show (`checkin.manage`); save, withdraw and delete announcements (`announcements.manage`). Each action takes the hostel from the URL slug, confirms the record belongs to that hostel before calling the RPC, and never trusts a tenant id from the form.
- Errors map to plain messages: AS409 and 23P01 → bed just assigned to someone else; 22023 → reason needed for another room type; 55000 → state-specific text (occupied bed, no-show before day 7); AS402 → payment threshold, a hostel admin can override with a reason. Raw database text is never shown.
- `src/lib/server/actions/resident-profile-actions.ts`: the student's own profile and emergency contact; the hostel comes from the site, the student from the session, and no resident id is accepted from the form. A student with no booking at the hostel gets the same message whether or not they exist elsewhere.
- Validation in `src/lib/validation/allocation.ts` (Ghana phone numbers normalised to E.164; damage entered in cedis, stored in pesewas).

### Task 11 notes
- Staff page `/t/<hostel>/allocations` ("Bed allocation" in the menu, `allocations.read`). It shows one booking period at a time (default: the one running today, else the next) as a list of rooms and beds, per P4-G. No grid and no drag-and-drop.
- "Waiting for a bed" lists held and confirmed bookings in the period that have no bed. `allocations.manage` sees Assign, Move and Release. Beds of the booked room type are offered first; picking another type asks for the override reason. Release is offered only for assigned beds; a checked-in student is checked out instead.
- Blocking stays on the room page under Rooms & beds (`inventory.manage`). The bed map links to it.
- Student names appear only with `residents.read`; otherwise "Student". The map logic is the pure module `src/lib/bed-map.ts`.
- A shared `FormDialog` (`src/components/staff/form-dialog.tsx`) is used for these and the later Phase 4 staff actions.

### Task 12 notes
- Staff pages `/t/<hostel>/residents` (directory: status tabs, search by name, email or phone, 50 per page) and `/t/<hostel>/residents/<id>` (details, bookings with `bookings.read`, beds with `allocations.read`).
- Private details (gender, student ID number, emergency contact) are loaded only with `residents.read_sensitive`, through `get_resident_sensitive`. They are never in the directory query.
- Migration `20261203180000_add_staff_resident_rpcs.sql`: `update_resident` (name, email, phone, institution, programme, level; `residents.manage`), `update_resident_sensitive` (also needs `residents.read_sensitive`, so nobody edits what they cannot see) and `set_resident_blocked` (reason required, audited as `resident.block` / `resident.unblock`; unblocking returns the status the resident's stays imply). An unknown id and another hostel's resident give the same 42501.
- The directory search keeps only letters, digits, spaces and `@ . + ' -`, and the values are quoted in the PostgREST `or` filter.

### Task 13 notes
- Staff page `/t/<hostel>/check-in` (`checkin.manage`). "Arriving" lists students with an assigned bed whose stay starts within 7 days or has started, earliest first. "In residence" lists checked-in students, those leaving soonest first.
- Check-in dialog: "I have seen the student's ID" (required), keys issued, room condition, notes. A hostel admin also sees a payment override reason field (P4-B); the RPC refuses it from anyone else. Check-out: keys returned, room condition, a damage amount in cedis, notes.
- "Mark no-show" appears only from 7 days after the stay starts (D-5); before that the date it becomes available is shown.

### Task 14 notes
- Staff page `/t/<hostel>/announcements` (`announcements.manage`): new, edit, publish, withdraw (published) and delete (drafts only). Audience is all current residents or one booking period, with an optional "show until" date.
- The staff menu now shows Bed allocation, Residents, Announcements and Check-in; the "Phase 4" placeholders are removed.

### Task 15 notes
- `/portal` on the hostel site replaces the placeholder. It shows the student's current booking (reference, room type, period, price and deposit, hold countdown, bed), a progress timeline (request sent, approved and held, place confirmed, bed assigned, checked in, checked out, or where it stopped), the hostel's announcements for current residents, arrival information from the hostel's public profile (address, Ghana Post GPS, directions, call and WhatsApp, house rules, "bring your ID"), the student's own details and emergency contact form, and older bookings.
- Every read is the student's own: `my_stays` and `get_resident_sensitive` check the session; the residents row is read by `user_id` under RLS; announcements are filtered by RLS to current residents. No id from the URL or a form is used. The swapped-id E2E checks are in task 16.
- Payments are not shown yet (Phase 5); the hold notice tells the student to pay the deposit before the hold ends.

### Task 16 notes
- `tests/e2e-admin/phase4.spec.ts` drives the real screens against the fake API (seeded with a current term around today). A manager assigns, moves and releases a bed. The front desk checks a student in (the ID check is enforced), checks one out with a damage amount, and marks a no-show. The front desk reads residents and private details but cannot edit; another hostel's resident id gives Not found. The hostel admin edits details and private details and blocks a resident. A manager publishes an announcement and deletes a draft; the student sees the published notices and not the draft. The portal shows only the student's own stay even with another resident's id in the URL, and the student saves their details. A student and staff without the permissions cannot open the Phase 4 staff pages.
- The fake API does not prove RLS or the allocation rules. Those are covered by pgTAP 030-038 and the parallel tests (task 6).
- Staff dialogs (`FormDialog`) now announce success through the existing toast area (an `aria-live` region). Errors stay inline in the dialog.
- **IDOR review (criterion 4).** Every query on the new staff pages filters by the hostel in the URL (`access.tenantId`). Every staff action checks the record belongs to that hostel before calling its RPC, and the RPCs check permission and tenant again. The portal reads only by session (`my_stays`, `get_resident_sensitive`, residents by `user_id`, announcements by RLS) and never takes an id from the URL or a form. Swapped-id tests: pgTAP 036 (another hostel's stays and profile) and 038 (another hostel's admin, unknown id), and the E2E checks above.
- **Acceptance review (local).** 1: 20 parallel `assign_bed` give exactly 1 allocation, and a direct insert gives 23P01 (task 6). 2: a move never leaves 0 or 2 live allocations (tasks 3 and 6). 3: blocking an allocated bed is refused, and blocking a free bed reduces capacity (task 4). 4: see the IDOR review. 5: the check-in guard refuses an unpaid hold (stub until 5a), and only a hostel admin's override with a reason passes, audited as `checkin.override` (task 7). All five criteria pass locally. Phase 4 sign-off still needs the 9 Phase 4 migrations (`20261203100000` to `20261203180000`) applied on hosted dev and a check there.

### Task 17 notes
- CSS only, in `src/app/globals.css` (tokens and classes) plus small class changes; no new dependency and no new client JavaScript on public pages (the stagger index is rendered by the server). Built with the `frontend-design` skill; "Motion Design" and "UI UX Pro Max" are not installed.
- What moves: room cards after the first lift into place (movement only, no fade) as they scroll in, 50 ms apart (`animation-timeline: view()`; browsers without it show them at once); room photos zoom to 1.04 inside their frame on hover or keyboard focus (pointer devices only); the Home call-to-action row rises once on load (the hero photo and heading never animate); buttons press to 0.98; dialogs open in 320 ms and close in 200 ms with the shared curves; the staff mobile menu drops in; skeletons shimmer while loading; the booking confirmation's check icon settles and its message rises; full page loads cross-fade where supported.
- Restraint (`frontend-design` guidance): there are no fade-ins on every section. Home has only the hero and the rooms list, so the card reveal is the one scroll moment. Staff pages get buttons, dialogs, menu, skeletons and toasts only.
- Not animated: Next.js client-side navigation (same-document view transitions need React's experimental `ViewTransition`, which is not adopted). Only full page loads cross-fade.
- Reduced motion: every rule is inside `prefers-reduced-motion: no-preference`, and the existing global rule stays as a safety net.

## Phase 5a: Invoices & manual payments (started 2026-12-16)

Build order: database (migrations + RLS + pgTAP) → server → UI, one task at a time, stopping after each for "Continue to task N". Phases 2, 3 and 4 remain not signed off; their open items above still apply. Acceptance criteria: IMPLEMENTATION_PLAN §Phase 5a. Online payment (gateway, webhooks, reconciliation) stays in Phase 5b.

### Tasks
- [x] 1. Finance tables: `tenant_counters`, `invoices` (generated `balance_minor`), `invoice_items`, `payments` (gateway columns present, unused until 5b), `refunds`; read-only RLS (resident own issued and later, staff `finance.read`), no write grants, audit, pgTAP — done locally (2026-12-16); migration `20261216100000` **not yet applied on hosted dev**
- [ ] 2. Numbering: `app.next_number(tenant, kind)` for `INV-YYYY-NNNNN` and `RCT-YYYY-NNNNN`; 20 concurrent issues unique and gap-free on real Postgres (criterion 5)
- [ ] 3. Invoice RPCs: create draft, add/remove item (draft only), issue, void (no successful payment, reason required); issued invoices immutable (criterion 1)
- [ ] 4. Invoice on approval: replace `approve_booking_request` (new migration) so approval issues the booking invoice (P5-A)
- [ ] 5. `tenant-private` bucket, storage RLS, evidence upload pipeline (images re-encoded, PDF allowed, ≤ 5 MB), signed URLs ≤ 5 minutes
- [ ] 6. `record_manual_payment`: methods, evidence, paid amount and status (partial, full, over; P5-B), receipt number, automatic confirmation at the deposit (criterion 3); real `reservation_paid_percent` replaces the Phase 4 stub (criterion 2, table-driven tests)
- [ ] 7. Refunds: request, approve by a different user (D-15), reject, mark processed with a reference; sum of non-rejected refunds ≤ payment (criterion 4)
- [ ] 8. Lifecycle follow-ups: expiry voids an unpaid invoice; cancel after payment flags a refund (P5-F); check-out damage creates a damage invoice (P5-H)
- [ ] 9. Server actions for tasks 3-8, with permission checks and error mapping
- [ ] 10. Staff "Payments" screens: invoices list (status, overdue, search), invoice detail (items, payments, refunds, void, record payment, request refund), refunds queue
- [ ] 11. Booking and desk integration: invoice summary on the reservation page; check-in desk shows only "payment threshold met: yes/no"
- [ ] 12. Payment instructions in hostel settings (MoMo merchant number and name, bank details, free text; P5-G)
- [ ] 13. Printable HTML receipts for staff and the student (P5-D)
- [ ] 14. Student portal finance: invoices, balance, due date, overdue, how to pay, receipts; read-only during suspension (D-16)
- [ ] 15. E2E, accessibility and IDOR review (Playwright + axe at 360 and 1280 px; swapped-ID tests for invoices, receipts and evidence); acceptance review

### Phase 5a decisions (product owner approved the plan with these defaults, in chat, 2026-12-16)
- P5-A One invoice per approved booking for the full quoted amount, issued at approval, due when the hold expires. The deposit (`quoted_deposit_minor`) is the confirmation threshold, not a separate invoice. Deposit policy `none`: confirmed at approval as today.
- P5-B Overpayment allowed after a warning; the invoice becomes `paid`, the extra shows as credit (negative balance) and is flagged for a refund.
- P5-C Evidence required for every manual payment, cash included (D-15). The recording staff member cannot delete it afterwards.
- P5-D Receipts are printable HTML (browser "Save as PDF"); no PDF library. One receipt per successful payment.
- P5-E Staff "confirm with reason" (Phase 3) stays, for hostel admins only; audited.
- P5-F Refunds are recorded only; money is returned outside the system and the reference noted. When a paid booking is cancelled, staff see the D-7 suggested amount and raise the request themselves.
- P5-G Students pay the hostel directly (MoMo merchant number, bank, cash) using instructions from settings; staff record it. No student proof upload in 5a.
- P5-H No automatic late fees in 5a (overdue flag only). A damage amount at check-out creates a separate issued damage invoice.
- P5-I Currency: GHS only.
- P5-J Check-in threshold: paid ÷ total of the booking invoice, compared with `min_paid_percent_for_checkin`; the Phase 4 hostel-admin override stays.

### Migrations to apply (product owner)
- Phase 3's 8 and Phase 4's 9 pending migrations first.
- Phase 5a migrations are listed per task as they land.
- Task 1: `20261216100000_create_finance_tables.sql`.

### Test results
| Date | Task | Test | Result |
|---|---|---|---|
| 2026-12-16 | 1 | `001_schema_security` + `039_finance_tables` (PGlite) | 2/2 files passed; 039 has 47 assertions: draft totals follow lines; an issued invoice's total, due date and lines cannot change and it cannot be deleted or returned to draft (criterion 1); one live booking invoice per booking; manual payments need evidence, which cannot be removed; receipt numbers and amounts are fixed; overpayment gives a negative balance (P5-B); refunds cannot exceed the paid amount or be approved by the requester; audit; students see only their own issued invoices (swapped ids return nothing), also during suspension (D-16); front desk and other hostels see nothing |
| 2026-12-16 | 1 | `npm run test:db` | 44/44 passed (4 files) |

### Task 1 notes
- `tenant_counters` lives in the `private` schema (no API access): only the numbering function of task 2 needs it. Numbers run continuously per hostel; the year in `INV-2026-00001` is the issue year.
- `invoices.kind` (`booking`, `damage`, `other`) is added to DATABASE_DESIGN's columns so one live booking invoice per booking (P5-A) can be enforced while a damage invoice (P5-H) can still point at the same booking.
- Drafts have no number; a number and issue time are set together when issued.
- Triggers enforce what the RPCs will rely on, also for the database owner: issued invoices fixed apart from status, paid, refunded and void fields; lines only on drafts; payments never deleted, their amount, evidence and receipt number never changed, a succeeded payment only becomes reversed; refunds move requested → approved or rejected → processed.
- Table count in `001` is now 27.
