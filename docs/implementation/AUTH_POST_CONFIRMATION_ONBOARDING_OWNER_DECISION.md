# Auth Post-Confirmation Patient Onboarding — Owner Decision Document

## 1. Document Control

| Field | Value |
|---|---|
| **Date** | 2026-12-23 |
| **Repository** | `jiko-medcore/MedAeterna` |
| **Pull Request** | [#54](https://github.com/jiko-medcore/MedAeterna/pull/54) |
| **Branch** | `fix/auth-role-integrity-main` |
| **Base Branch** | `main` |
| **Current Commit (`HEAD`)** | `3accc292e5411252f32e343748dfdc06175c30f7` |
| **Status** | `PENDING OWNER DECISION — NO IMPLEMENTATION AUTHORIZED` |

---

## 2. Decision Requested

An explicit architectural and product-configuration decision is requested to resolve the patient-onboarding gap when email confirmation is enabled in Supabase Auth:

- **Why the current fail-closed behavior is intentional:** Commit `3accc292e5411252f32e343748dfdc06175c30f7` (`backend/app/modules/auth/service.py`) deliberately skips profile creation, patient-role assignment, and `delete_user()` rollback whenever `supabase.auth.sign_up()` returns no authenticated `session`. In Supabase Auth (`supabase-auth==2.27.1` / GoTrue `v2.199.0`), a sessionless `sign_up()` response cannot positively prove that the current request created the Auth account (duplicate confirmed users return an obfuscated `User` with `identities=[]`, and duplicate unconfirmed users return the existing unconfirmed `User`). Failing closed prevents existing accounts—including `staff`, `practitioner`, `org_admin`, and `system_admin` accounts—from being granted `patient` privileges or deleted by rollback.
- **Consequence for confirmed-email patients:** Commit `c0b9d625cd06eff2a2dfa3fc0119263d99c33561` also made `ensure_profile_exists()` (called by `login_user()` and `GET /auth/me`) strictly role-neutral so non-patient accounts cannot acquire `patient` permissions upon login. Consequently, if production Supabase requires email confirmation (`GOTRUE_MAILER_AUTOCONFIRM=false`), a legitimate newly registered patient receives `{"status": "pending_verification", ...}` without a `profiles` row or `patient` role assignment, and subsequent email confirmation + login will create their `profiles` row but leave them **without** the canonical `patient` role.

---

## 3. Verified Current Behavior

### 3.1 Immediate-Session Signup (`res.session` present)
- **Confirmed code (`backend/app/modules/auth/service.py:23-108`):** `POST /auth/signup` (`backend/app/modules/auth/router.py:27-37`) calls `signup_user(req.email, req.password)` → `supabase.auth.sign_up(...)`.
- `_has_verified_new_account_session(res)` (`service.py:23-35`) returns `True` only when `res.session` is present with a non-empty `access_token` (and `res.user.id` is non-empty).
- Under verified GoTrue `v2.199.0` behavior (`POST /signup` with `GOTRUE_MAILER_AUTOCONFIRM=true`), a `Session` is issued only when a brand-new user is created; duplicate emails return an error rather than a `Session`.
- `signup_user()` resolves the canonical global `system` `patient` role via `resolve_canonical_role(...)` (`service.py:67-71`), inserts `{"id": user_id, "email": email}` into `public.profiles` (idempotent on `23505`), and assigns the role via `assign_onboarding_role(..., role_id=str(patient_role["id"]))` (`service.py:88-95`).
- If any step in onboarding fails, `signup_user()` rolls back the newly created Auth user via `supabase_admin.auth.admin.delete_user(user_id)` (`service.py:98-107`) and raises the `HTTPException`.

### 3.2 Sessionless Signup (`res.session` is `None`)
- **Confirmed code (`backend/app/modules/auth/service.py:45-64`):**
  - If `res.user` or `res.user.id` is missing/empty, `signup_user()` fails closed with `HTTPException(status_code=500, detail="Signup failed")`.
  - If `res.user.id` is present but `_has_verified_new_account_session(res)` is `False`, `signup_user()` logs a non-sensitive diagnostic and returns `{"status": "pending_verification", "message": "Check your email to confirm account"}` **without** creating a `profiles` row, **without** resolving or assigning the `patient` role, and **without** calling `delete_user()`.

### 3.3 Post-Confirmation Login and `/auth/me`
- **Confirmed code (`backend/app/modules/auth/service.py:112-167`, `backend/app/modules/auth/router.py:20-23`):**
  - After confirming their email, when the user calls `POST /auth/login` (`login_user()`) or `GET /auth/me` (`me()`), both call `ensure_profile_exists(user_id, user_email)`.
  - `ensure_profile_exists()` (`service.py:112-138`) checks `public.profiles` by `id` and inserts `{"id": user_id, "email": user_email}` if missing (tolerating `23505`). It **never** calls `resolve_canonical_role()`, `assign_onboarding_role()`, `user_roles`, or `change_user_role_assignment`.
  - **Consequence:** A `profiles` row is created on first login, **no `patient` role is assigned**, `/auth/me` does not alter role state, the account cannot access patient-only endpoints that require the `patient` role, and a legitimate new patient registered under `GOTRUE_MAILER_AUTOCONFIRM=false` cannot become fully onboarded without a separate mechanism.

### 3.4 Rollback Restrictions
- `supabase_admin.auth.admin.delete_user(user_id)` is strictly gated behind `_has_verified_new_account_session(res)` (`service.py:55-107`). Existing or ambiguous accounts returned without a session can never be deleted by rollback.

---

## 4. Production Configuration Status

| Layer | Evidence | Status |
|---|---|---|
| **Local Supabase CLI config** | `backend/supabase/config.toml:241-242` (`[auth.email]`): `enable_confirmations = false` | **Confirmed (Local only)** |
| **Local GoTrue container** | `supabase_auth_backend` (`gotrue:v2.199.0`): `GOTRUE_MAILER_AUTOCONFIRM=true` | **Confirmed (Local only)** |
| **Repository deployment / env files** | No `render.yaml`, `.env.example`, or deployment script in `MedAeterna` specifies hosted Supabase Auth confirmation settings. | **Confirmed (Absent from repo)** |
| **Hosted / Production Supabase** | Controlled by Supabase project Auth → Email ("Confirm email" / `GOTRUE_MAILER_AUTOCONFIRM`). Cannot be established from repository files without accessing protected deployment/project settings. | **UNKNOWN — OWNER/DEPLOYMENT ADMIN CONFIRMATION REQUIRED** |

> [!IMPORTANT]
> Local `backend/supabase/config.toml` (`enable_confirmations = false`) **must not** be assumed to reflect production. The owner or deployment administrator must verify the hosted Supabase project's actual "Confirm email" / `GOTRUE_MAILER_AUTOCONFIRM` setting.

---

## 5. Non-Negotiable Security Invariants

Every proposed solution must preserve all of the following invariants:

1. A `patient` role must never be assigned merely because an Auth user exists.
2. A verified email address alone must never establish patient eligibility.
3. A returned `user.id` without reliable ownership/provenance evidence must never authorize `patient`-role assignment.
4. Existing `practitioner`, `staff`, `org_admin`, and `system_admin` accounts must not receive `patient` roles through generic login or profile reconciliation.
5. `login_user()` and `GET /auth/me` (`ensure_profile_exists()`) must remain strictly role-neutral.
6. A signup rollback must never delete an account that the current request did not positively establish it created.
7. Role assignment must use the canonical global `system` `patient` role (`resolve_canonical_role`).
8. Role assignment must be idempotent and safe under retries (`assign_onboarding_role`).
9. Every onboarding role assignment must be auditable (`change_user_role_assignment` RPC / `role_assignment_audit`).
10. Failures must not silently grant privileges or falsely report completed onboarding.
11. The backend must not trust arbitrary client-supplied metadata (e.g., `user_metadata`) as proof of patient-signup provenance.
12. Any trusted event, hook, or endpoint must authenticate its caller and validate account identity and provenance independently.
13. Existing `role_assignment_service.py` safeguards (`role_type`, `is_active`, `organization_id IS NULL`, `role_id`-only DB re-resolution, and `authorize_role_change`) must remain intact.

---

## 6. Architecture Options (Proposals Only — Not Authorized)

### Option A — Keep Current Fail-Closed Behavior & Require Immediate-Session Signup
- **Mechanism:** Keep `signup_user()` as-is and require production Supabase to run with `GOTRUE_MAILER_AUTOCONFIRM=true` (email confirmation disabled for public signup).
- **Advantages:** Zero new code, zero schema changes, zero new attack surface; `res.session` positively proves new-account creation.
- **Disadvantages & Risks:** **Fails if email confirmation is required** for product, healthcare compliance, or anti-abuse/spam-prevention reasons. Any future change enabling email confirmation in Supabase would silently break new patient role provisioning. Disabling email confirmation also allows unverified email addresses to immediately obtain active sessions unless another verification step exists.

### Option B — Server-Controlled Auth Account Creation (`supabase_admin.auth.admin.create_user`)
- **Mechanism:** Replace client-style `supabase.auth.sign_up()` in `signup_user()` with server-side `supabase_admin.auth.admin.create_user(...)` (plus explicit confirmation/invite email dispatch if confirmation is required).
- **Trust Assumptions & Limitations:** `admin.create_user()` fails with an explicit duplicate-user error if the email already exists, so a successful return **positively proves** the backend created a brand-new Auth user—even when `email_confirm=False`! However, `admin.create_user()` **does not** automatically send a confirmation email when `email_confirm=False` (unlike `POST /signup` or `admin.invite_user_by_email` / `auth.admin.generate_link(type="signup")`), and calling it from an unauthenticated public endpoint introduces **email-enumeration risk** unless the API masks duplicate-email errors into a generic response (e.g., returning `pending_verification` on duplicate without creating/assigning roles).
- **Advantages:** Positively distinguishes new vs. existing accounts on the server; safe rollback on failure; no schema changes required if immediate confirmation or `generate_link` + existing Resend mailer is used.
- **Disadvantages:** Requires careful anti-enumeration response shaping, rate limiting, and explicit confirmation-email delivery if `email_confirm=False`.

### Option C — Trusted Auth Event or Webhook (Supabase Auth Hook / DB Trigger)
- **Mechanism:** Configure a Supabase Auth Hook (e.g., Send Email / After User Created) or PostgreSQL trigger on `auth.users` to assign the `patient` role when a user is created or confirmed.
- **Trust Assumptions & Risks:** **A generic `user.created` or email-confirmation event alone does NOT prove patient provenance.** Organization admins, practitioners, and staff are also created in `auth.users` (e.g., `backend/app/modules/organizations/service.py:37` calls `admin.create_user` with `email_confirm: True`). Relying on `user_metadata` set by a client or even `email_confirm` status risks granting `patient` to staff/admin accounts unless a trusted server-side provenance record exists. Additionally, asynchronous hooks can fail after Auth creation, leaving accounts partially onboarded without synchronous error feedback to the signup caller, and Supabase Auth Hooks require hosted Supabase configuration outside the Python test suite.

### Option D — Authenticated Post-Confirmation Completion Endpoint (with Trusted Provenance)
- **Mechanism:** Record a trusted server-side pending-onboarding intent (e.g., a DB table `pending_patient_onboarding` keyed by `user_id` or signup token, written **only** by `POST /auth/signup` when ownership is verified or via server-controlled creation) and expose an authenticated `POST /auth/onboarding/complete` endpoint that verifies `current_user`, confirms `email_confirmed_at` is set, consumes the trusted provenance record, and calls `assign_onboarding_role()`.
- **Advantages:** Explicitly separates authentication (`/auth/login`, `/auth/me` remain role-neutral) from post-confirmation onboarding; full auditability and idempotency.
- **Disadvantages:** Requires a **new DB migration/table**, a new API endpoint, and frontend changes (`frontend/patient_app`) to invoke it after confirmation; still requires solving how `POST /auth/signup` itself proves ownership before writing the provenance record (so it depends on Option B or a signed signup flow to avoid writing provenance for duplicate accounts).

---

## 7. Comparative Assessment

| Criterion | Option A (Require Immediate Session) | Option B (Server-Controlled `admin.create_user`) | Option C (Trusted Auth Event / Hook) | Option D (Post-Confirmation Endpoint) |
|---|---|---|---|---|
| **Account ownership proof** | High (with `AUTOCONFIRM=true`); **None** if `AUTOCONFIRM=false` | **High** (server `create_user` succeeds only for new accounts) | Low–Medium (unless paired with server provenance) | Depends on signup provenance (needs Option B or equivalent) |
| **Patient-signup provenance** | High (`POST /auth/signup` only) | **High** (`POST /auth/signup` only) | **Low** (`auth.users` is shared by staff/admin/org_admin) | High **if** provenance table is server-written only |
| **Email confirmation** | Requires disabling confirmation | Supports `email_confirm=False` + `generate_link`/mailer | Fires on confirmation/creation | Can verify `email_confirmed_at` before role grant |
| **Privilege escalation risk** | Low (fail-closed) | **Low** (duplicate email fails before role grant) | **High** if hook cannot reliably exclude staff/admins | Low (if provenance record is strictly server-gated) |
| **Duplicate handling** | Safe (`422` when autoconfirm; fail-closed `session=None`) | Safe (server catches duplicate; must mask response for anti-enumeration) | Risky (must handle duplicate events & non-patient users) | Safe if provenance lookup is idempotent & single-use |
| **Idempotency** | High | High (with `assign_onboarding_role`) | Medium (requires webhook idempotency keys) | High |
| **Failure recovery** | Synchronous rollback (`delete_user`) | Synchronous rollback (`delete_user`) | Asynchronous; partial onboarding harder to surface | Synchronous to caller; retryable on `/complete` |
| **Auditability** | High (`change_user_role_assignment` audit) | High (`change_user_role_assignment` audit) | Medium (depends on hook/trigger actor context) | High (`change_user_role_assignment` audit) |
| **Schema impact** | **None** | **None** | Potentially trigger/audit changes | **New migration/table required** |
| **Operational complexity** | Low (locks prod to `AUTOCONFIRM=true`) | Medium (confirmation email via `generate_link` + Resend, rate limiting) | High (hosted Auth hooks, secret rotation, async monitoring) | High (migration + new endpoint + Flutter client update) |
| **Testing requirements** | Unit + integration (already covered) | Unit + mocked `admin.create_user` + `generate_link` + anti-enumeration | Hosted/local GoTrue hook integration tests | Migration + endpoint + client E2E tests |

---

## 8. Recommendation (Not Approved — Pending Owner Confirmation)

**Conditional Recommendation:**

1. **If production Supabase intentionally disables email confirmation (`GOTRUE_MAILER_AUTOCONFIRM=true`):** **Option A** is sufficient and ready now—no additional code or schema changes are needed, and PR #54's fail-closed guard protects against accidental confirmation-mode changes.
2. **If production Supabase requires email confirmation (`GOTRUE_MAILER_AUTOCONFIRM=false`):** **Option B** (server-controlled `admin.create_user` + `admin.generate_link(type="signup")` delivered via the existing Resend email service, with masked duplicate-email responses for anti-enumeration and rate limiting) is recommended over Options C and D because it:
   - Positively proves new-account ownership on the backend without trusting `session=None` responses.
   - Preserves `POST /auth/signup` as the sole public patient-provenance boundary (never touching `auth.users` rows created by staff/admin workflows).
   - Keeps `login_user()` and `GET /auth/me` strictly role-neutral.
   - Requires **no database schema migration** and **no frontend API contract changes** (can still return `pending_verification`).

*Assumptions:* Option B assumes Resend (`RESEND_API_KEY`, already required by `backend/app/core/config.py`) is operational in production and that `supabase_admin.auth.admin.generate_link` is available in `supabase-auth==2.27.1` (unverified until authorized for implementation).

---

## 9. Explicit Owner Decisions Required

1. **Is email confirmation required in production for public patient signup?**
2. **What is the actual production `GOTRUE_MAILER_AUTOCONFIRM` / "Confirm email" setting in hosted Supabase?**
3. **Which architecture option is approved (Option A, B, C, or D)?**
4. **Is a schema change / new migration permitted if Option D (or a provenance table) is selected?**
5. **Who owns the trusted onboarding mechanism and confirmation email delivery (Backend API vs. Supabase Auth)?**
6. **What is the required API/UX behavior for duplicate registrations (anti-enumeration `pending_verification` vs. explicit conflict)?**
7. **What rollout, rate-limiting, and recovery requirements must be satisfied before production release?**

---

## 10. Implementation Acceptance Criteria (For Future Approved Work)

Any future authorized implementation must satisfy:
- **New-account immediate & confirmed-email patient signup:** Canonical global `system` `patient` role assigned via `assign_onboarding_role(..., role_id=...)`.
- **Duplicate confirmed, duplicate unconfirmed, and privileged (`staff`/`practitioner`/`org_admin`/`system_admin`) emails:** Never assigned `patient` role; never deleted by rollback.
- **Role-neutral reconciliation:** `ensure_profile_exists()`, `login_user()`, and `GET /auth/me` never resolve or assign roles.
- **Failure & retry safety:** Partial failures roll back only positively proven newly created accounts; retries are idempotent without duplicate `user_roles` or `profiles`.
- **Required tests:** Unit and integration tests covering new, duplicate (confirmed & unconfirmed), privileged, missing-ID, rollback-failure, and post-confirmation login/`/auth/me` paths.

---

## 11. Decision Record

| Decision Item | Owner Response |
|---|---|
| **Production `GOTRUE_MAILER_AUTOCONFIRM` value** | `PENDING OWNER/DEPLOYMENT ADMIN CONFIRMATION` |
| **Email confirmation required in production?** | `PENDING OWNER DECISION` |
| **Approved architecture option (A / B / C / D)** | `PENDING OWNER DECISION` |
| **Schema change permitted?** | `PENDING OWNER DECISION` |
| **Approved by / Date** | `PENDING` |

---

## 12. Implementation Authorization

**No implementation is authorized by this document.** No Auth hook, database trigger, post-confirmation endpoint, runtime authentication change, or migration may be implemented until the owner records explicit approval in Section 11 or issues a separate implementation authorization.
