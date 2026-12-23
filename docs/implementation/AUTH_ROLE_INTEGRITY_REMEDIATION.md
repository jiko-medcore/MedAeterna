# Auth Role Integrity Remediation — Implementation Report

**Date:** 2026-12-22
**Workstream:** Backend Authentication, Role Integrity, Supabase and Mobile API
**Branch:** `fix/auth-role-integrity-and-onboarding`
**Starting commit SHA:** `74da29cb7e790f806559dda9d9d8ef28e0cd1518`
**Migration ID:** `20261222120000_patient_role_integrity`

## 1. Original incident and symptoms

- Production `POST /auth/login` returned HTTP 500 with a traceback ending at `backend/app/modules/auth/role_assignment_service.py:24` (`maybe_single().execute()`).
- Read-only production investigation confirmed PostgREST `PGRST116` (`HTTP 406`, `"The result contains 2 rows"`, `"Cannot coerce the result to a single JSON object"`).
- Production `OPTIONS /auth/signup` returned HTTP 405 (`Allow: POST`) in Render logs.

## 2. Confirmed root causes

1. **Duplicate global `patient` roles.** `public.roles` held two rows with `name='patient' AND organization_id IS NULL`:
   - legacy `f1eb086c-0224-452a-8b40-57b50f3de241` (`role_type='organization'`, `is_active=true`, created 2026-02-21, UNMAPPED by `role_catalogue.classify_role_assignment`), holding 2 `role_permissions` rows (`read_patient_summary`, `view_patient`);
   - canonical `42247c97-b8c9-40b2-9f65-b2fbeb45a6ea` (`role_type='system'`, `is_active=true`, created 2026-05-04), holding 0 permission mappings.
   - `roles_name_org_unique UNIQUE (name, organization_id)` is not NULL-safe under PostgreSQL's default `NULLS DISTINCT`, so multiple global rows with the same name are permitted.
   - `_find_role()` filtered only on `name` and `organization_id` and used `.maybe_single()`, so it matched both rows and failed with `PGRST116` when `login_user()` → `ensure_profile_exists()` → `assign_onboarding_role()` → `_change_assignment()` ran for a user without an active canonical assignment.
   - `ensure_profile_exists()`'s stricter query (`role_type='system'`, `is_active=true`) returned exactly one row, so execution passed through to `_find_role()` and failed there.

2. **Non-idempotent onboarding and unsafe signup rollback.** The `change_user_role_assignment()` RPC raises SQLSTATE `23505` (`'role assignment is already active'`) on repeated active assignment; `assign_onboarding_role()` performed no active-assignment precheck; `signup_user()` had an unused patient-role lookup, inserted a non-existent `profiles.type` column, and deleted the auth user on any onboarding exception.

3. **OPTIONS 405 / CORS (separate).** `CORSMiddleware` registration is commented out in `backend/main.py` (commit `648df05`), and `/auth/signup` is POST-only. Mobile clients use native Flutter HTTP clients (`package:http` / Dio) and do not send `Origin` or OPTIONS preflight, so this is not the cause of the native mobile login 500.

## 3. Backend changes and reasoning

| File | Change | Reasoning |
|---|---|---|
| `backend/app/modules/auth/role_assignment_service.py` | Rewrote `_find_role()` to filter by `name`, expected `role_type` (`system` for global/NULL org, `organization` for org scope), `is_active=True`, and `organization_id IS NULL` or exact org match; explicit cardinality (404 none, 409 ambiguous, never pick first row); canonical validation via `role_catalogue.classify_role_assignment()` plus explicit row-name/id check. Added `resolve_canonical_role()`, `_rpc_change_assignment()`, active-assignment precheck, and narrow `23505 'role assignment is already active'` no-op handling with fail-closed concurrent-revocation check. Replaced optional `role` dict parameter with `role_id`, always re-resolving canonical attributes from the DB before policy/RPC. | Eliminates PGRST116, prevents legacy org-type/NULL-org patient rows or forged role IDs from ever being selected or authorized, preserves `authorize_role_change()` and service-role-only RPC, makes repeated/revoked/concurrent onboarding safe. |
| `backend/app/modules/auth/service.py` | `signup_user()`: removed unused role lookup; requires `res.session` (`access_token`) to positively prove new-account ownership before profile/role writes or `delete_user()` rollback (failing closed when `session` is `None` or `user.id` is missing); resolves canonical role once; profile insert uses actual `public.profiles` columns (`id`, `email`) and tolerates unique race; passes `role_id` (not a role dict) into idempotent onboarding; rollback only for proven newly created accounts; logs exception types without sensitive data. `ensure_profile_exists()`: separated general profile reconciliation from patient role assignment so `login_user()` and `GET /auth/me` only reconcile `public.profiles` and never grant the `patient` role. | Fixes observed production signup `PGRST204` (`Could not find the 'type' column of 'profiles'`), prevents duplicate/unconfirmed/obfuscated `sign_up()` responses without a session from acquiring the `patient` role or being deleted by rollback, prevents staff/practitioner/admin accounts from receiving the `patient` role during login or `/auth/me`, and keeps login and `/auth/me` profile reconciliation idempotent. |

**Security properties preserved:** RLS policies, database grants, `service_role`-only `change_user_role_assignment()` RPC, `authorize_role_change()` delegation rules, and token validation are unchanged. Independent security review found a HIGH-severity latent forged-`role`-dict escalation in the initial implementation; this was corrected by switching to `role_id` plus mandatory DB re-resolution and explicit row-name/id checks.

## 4. Database migration details

**Migration:** `backend/supabase/migrations/20261222120000_patient_role_integrity.sql` (PostgreSQL 15+ required; local version verified 17.12).

- `BEGIN`, `SET LOCAL lock_timeout = '10s'`, `SHARE ROW EXCLUSIVE` locks on `roles`, `role_permissions`, `user_roles`, `permissions`.
- Attribute-based identification (no production UUIDs hardcoded in logic; guarded UUID NOTICE only): canonical `name='patient' AND role_type='system' AND organization_id IS NULL`; legacy `name='patient' AND role_type='organization' AND organization_id IS NULL`. Fails on >1 candidate or unexpected global patient shapes.
- When both exist: asserts canonical attributes, transfers legacy `role_permissions` with `INSERT ... ON CONFLICT (role_id, permission_id) DO NOTHING`, checks `user_roles` conflicts under `IS NOT DISTINCT FROM`, repoints `user_roles.role_id`, deletes legacy permission mappings and the legacy `roles` row. `role_assignment_audit` is append-only and never rewritten.
- Legacy-only case promotes the sole legacy row in place (stable ID). Canonical-only / none cases are no-op / seed.
- Replaces `roles_name_org_unique` with `UNIQUE NULLS NOT DISTINCT (name, organization_id)` (same constraint name).
- Seeds/normalizes exactly one canonical global system patient role and ensures `read_patient_summary` and `view_patient` permissions exist and are mapped (preserves production mappings; seeds baseline on clean installs).
- Postcondition assertions abort the transaction on any unexpected state; verification SELECTs included as comments.

**Seed scripts hardened** (pre-migration-safe, deterministic): `backend/sql/Roles_and_Permissions/insert_roles.sql` (removed legacy `patient` insert, guarded remaining default roles with `NOT EXISTS`), `backend/sql/inset_system_to_roles.sql`, `backend/sql/seed_system_and_organization_role.sql`. Both `inset_system_to_roles.sql` and `seed_system_and_organization_role.sql` wrap reconciliation in `BEGIN ... COMMIT`, insert one canonical `system` `patient` row when none exist, safely normalize/promote in-place when exactly one global `patient` row exists (preserving its `id` and `user_roles`/`role_permissions` FKs), and `RAISE EXCEPTION` without modifying any rows or FKs if multiple global `patient` rows exist (requiring manual owner-reviewed reconciliation).

### Auth Signup Ownership & Email-Confirmation Limitation

- **Verified SDK/GoTrue behavior (`supabase_auth` `2.27.1` / GoTrue `v2.199.0`):** `POST /signup` only issues an authenticated `Session` when a brand-new account is created with auto-confirm enabled (`GOTRUE_MAILER_AUTOCONFIRM=true`). When `session` is `None`, GoTrue responses cannot positively prove new-account ownership (duplicate confirmed accounts return an obfuscated `User` with `identities=[]`, and duplicate unconfirmed accounts return the existing unconfirmed `User`).
- **Fail-closed behavior:** `signup_user()` only provisions `profiles`, assigns the canonical `patient` role, and permits `delete_user()` rollback when `res.session` (with `access_token`) and `res.user.id` are both present. When `res.session` is `None`, `signup_user()` does not assign any role, does not write `profiles`, and never calls `delete_user()`. `ensure_profile_exists()`, `login_user()`, and `GET /auth/me` remain strictly role-neutral.
- **Limitation / Owner Decision:** If email confirmation is enabled in production (`GOTRUE_MAILER_AUTOCONFIRM=false`), `signup_user()` returns `pending_verification` without assigning the `patient` role, and confirmed patients will not receive `patient` on login or `/auth/me`. Supporting email-confirmation patient onboarding safely requires an explicit verified-ownership mechanism (e.g., server-side `admin.create_user` or post-confirmation webhook/endpoint) approved by the owner.

**Rollback:** see Section 11.

## 5. Local Supabase setup and seed results

- Connected Supabase CLI MCP at `http://127.0.0.1:58561/mcp` confirmed: local dev stack (`DB_URL` `127.0.0.1:58562`), PostgreSQL `17.12`, 7 pre-existing migrations applied, `public.roles` initially 0 rows. **Not a remote hosted project.**
- Applied migration locally via `psql -v ON_ERROR_STOP=1` (clean-install path): seeded canonical global system patient role `a8407202-b9a2-42ac-aeb7-6ad1f68254db` with `read_patient_summary`, `view_patient`, and `UNIQUE NULLS NOT DISTINCT (name, organization_id)`.
- Re-ran migration: idempotent no-op (`OK`).
- Simulated production-incident state inside a rolled-back transaction (both duplicate patient rows + legacy permission mappings): migration transferred permissions, repointed/deleted legacy role, produced exactly 1 global patient role with `UNIQUE NULLS NOT DISTINCT (name, organization_id)`.
- Re-ran all three seed scripts: no duplicate global patient roles created.
- Local end-to-end smoke test with dedicated local test user (`auth-remediation-smoke@example.com`, deleted afterwards): `POST /auth/signup` → 200; `POST /auth/login` (OAuth2 form `username`/`password`) → 200 with bearer token; repeated `GET /auth/me` → 200; repeated login → 200; exactly 1 active canonical `user_roles` row; `get_user_permissions` → `read_patient_summary`, `view_patient`.

## 6. Test commands and results

| Command | Result |
|---|---|
| `python3 -m pytest -q tests/auth` (env per CI) | **39 passed, 1 skipped** (skipped test is pre-existing DB-gated concurrency test) |
| `python3 -m pytest -q` (full backend suite) | **1594 passed, 1 skipped** |
| `python3 -m compileall -q app tests` | OK |
| Local migration chain + incident-shaped simulation + seed re-run (rolled back) | OK |
| Local Supabase end-to-end auth smoke test | OK |

New tests in `backend/tests/auth/test_auth_onboarding.py` cover canonical resolution filters, 0/1/2 row cardinality, legacy org-type NULL-org rejection, org-specific scope, forged `role_id`/`role` rejection, active no-op, revoked reactivation, narrow 23505 handling, concurrent race, profile unique race, signup success/failure rollback safety, login, repeated `/auth/me`, and `org_admin` org-scoped onboarding. `backend/tests/auth/test_role_assignment_service.py` mock helper was extended for list-shaped results / `limit()`.

## 7. Mobile integration findings

- **Patient app** (`frontend/patient_app`): native `package:http` client; `POST /auth/signup` JSON `{email,password}`, `POST /auth/login` form-urlencoded `{username,password}`, `Authorization: Bearer <token>` via `SharedPreferences`; no `Origin` header and no OPTIONS preflight. Login contract matches backend; the confirmed login 500 was caused by the backend role ambiguity, not CORS or request encoding.
- **Admin app** (`frontend/admin_app`): native Dio client; `POST /auth/login` sends JSON `{email,password}` while backend expects OAuth2 form `username/password` — a separate pre-existing contract mismatch outside this incident's scope.
- No mobile code changes were made (not part of the confirmed login 500 cause). Flutter test tooling was not executed (no Flutter SDK available in this environment; patient app has only a default `widget_test.dart`, admin app has no test directory).

## 8. CORS decision

**Decision:** leave `CORSMiddleware` commented out in `backend/main.py` (NOT APPLICABLE to this remediation). The middleware was deliberately disabled because no web frontend is active; native mobile clients do not perform browser CORS preflight. The `OPTIONS /auth/signup` → 405 finding remains documented as a separate issue; no manual OPTIONS workaround was added. If a browser/WebView client is introduced later, enable `CORSMiddleware` with an explicit `ALLOWED_ORIGINS` allowlist, never wildcard with credentials.

## 9. Deployment status

- `main` is protected (required status check `Backend verification`); PR + review/CI required. No direct push to `main`.
- No Render deploy CLI/API credentials or deploy hook are available in this environment (`render` CLI absent, no `RENDER_API_KEY`), and `supabase` CLI is not authenticated to remote projects (`AccessTokenRequiredError`). Supabase MCP is connected to the local stack only.
- Production migration safeguards (verified recoverable backup/snapshot, target project confirmation, Render deployment mechanism) could not be verified. **Production database mutation and production deployment were NOT executed.** Branch pushed and PR opened for owner deployment; see Section 10.

## 10. Outstanding risks and blockers (REQUIRES OWNER ACTION)

1. **Production database migration not applied** — requires owner/DBA confirmation of backup/snapshot for Supabase project `iyueixtpmzznyffshqon`, then apply `backend/supabase/migrations/20261222120000_patient_role_integrity.sql` via `supabase db push` / established migration mechanism. Pre-mutation verification queries are in the migration comments and Section 4.
2. **Production backend deployment not performed** — requires Render deploy access/hook or PR merge with auto-deploy. Verify deployed commit, `GET /health`, read-only role/permission/constraint checks, dedicated test-account login and `/auth/me`, and absence of `PGRST116` / `OPTIONS 405` in Render logs.
3. **Admin app login mismatch** (JSON vs OAuth2 form) and patient signup-session state gap are separate pre-existing mobile issues not changed here.
4. `role_assignment_audit` historical rows retain the legacy `role_id` after legacy role deletion (append-only history intentionally preserved).

## 11. Rollback procedure

**Application rollback:** revert the commit(s) on the remediation branch and redeploy the prior backend commit.

**Database rollback (emergency, manual reconciliation required — cannot resurrect deleted rows automatically):**

```sql
BEGIN;
ALTER TABLE public.roles DROP CONSTRAINT IF EXISTS roles_name_org_unique;
ALTER TABLE public.roles
  ADD CONSTRAINT roles_name_org_unique UNIQUE (name, organization_id);
COMMIT;
```

This restores the pre-constraint uniqueness shape only. If forensic restoration of the legacy role row is required, reinsert it explicitly from a verified backup after reviewing conflicts, and reconcile `role_permissions`/`user_roles` manually. Do **not** delete `role_assignment_audit` rows.
