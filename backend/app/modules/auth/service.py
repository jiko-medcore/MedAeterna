import logging

from fastapi import HTTPException
from postgrest.exceptions import APIError as PostgrestAPIError

from app.core.supabase_admin import supabase_admin
from app.core.supabase_client import supabase
from app.modules.auth.role_assignment_service import (
    assign_onboarding_role,
    resolve_canonical_role,
)

logger = logging.getLogger(__name__)


def _is_unique_violation(exc: Exception) -> bool:
    # Profile insert may race; treat duplicate profile as idempotent success.
    return isinstance(exc, PostgrestAPIError) and getattr(exc, "code", None) == "23505"


# ----- Signup Service [email & password] -----
def signup_user(email: str, password: str):
    res = supabase.auth.sign_up({
        "email": email,
        "password": password,
    })

    # Both immediate and email-confirmation signups must expose a verified Auth user ID
    # before we can safely provision the profile and canonical patient role.
    user = getattr(res, "user", None)
    raw_user_id = getattr(user, "id", None) if user is not None else None
    if not user or not raw_user_id:
        raise HTTPException(status_code=500, detail="Signup failed")

    user_id = str(raw_user_id)
    try:
        # Resolve canonical patient role before writes (fail-closed on ambiguity/missing).
        patient_role = resolve_canonical_role(
            role_name="patient",
            organization_id=None,
            role_type="system",
        )

        # Create patient profile (idempotent on unique conflict).
        # public.profiles has columns (id, email, full_name, created_at); no "type" column.
        try:
            supabase_admin.table("profiles").insert({
                "id": user_id,
                "email": email,
            }).execute()
        except Exception as exc:
            if not _is_unique_violation(exc):
                raise
            logger.info("Signup profile insert was idempotent for existing profile")

        # Idempotent onboarding assignment (no-op if already active; reactivates revoked).
        # Runs for both immediate and pending-verification signups so confirmed patients
        # already hold the canonical patient role before first login/me reconciliation.
        assign_onboarding_role(
            target_user_id=user_id,
            role_name="patient",
            organization_id=None,
            actor_id=None,
            reason="Patient account created through public signup",
            role_id=str(patient_role["id"]),
        )

    except HTTPException:
        # Genuine onboarding failure for a newly created account: rollback the
        # just-created auth user. Do NOT delete pre-existing accounts; this path
        # only runs for the user created by this signup call above.
        try:
            supabase_admin.auth.admin.delete_user(user_id)
        except Exception:
            logger.exception("Failed to rollback auth user after signup onboarding failure")
        raise
    except Exception as exc:
        try:
            supabase_admin.auth.admin.delete_user(user_id)
        except Exception:
            logger.exception("Failed to rollback auth user after signup onboarding failure")
        logger.warning("Signup onboarding failed: %s", type(exc).__name__)
        raise HTTPException(status_code=500, detail="Signup failed") from exc

    # Email confirmation required (profile + canonical patient role already provisioned)
    if not res.session:
        return {
            "status": "pending_verification",
            "message": "Check your email to confirm account",
        }

    return {
        "status": "success",
        "user_id": user_id,
    }


# ----- Ensure User Profile Exists -----
def ensure_profile_exists(user_id: str, user_email: str):
    """
    Ensure a profiles row exists for authenticated users. Sync Supabase Auth -> DB.
    Idempotent and safe for repeated login/me reconciliation calls.

    General profile reconciliation must never resolve or assign clinical/admin roles;
    explicit patient role assignment happens only during public patient signup.
    """
    # ---- Check if profile exists ----
    profile = (
        supabase_admin
        .table("profiles")
        .select("id")
        .eq("id", user_id)
        .limit(1)
        .execute()
    )

    if not (profile.data or []):
        try:
            supabase_admin.table("profiles").insert({
                "id": user_id,
                "email": user_email,
            }).execute()
        except Exception as exc:
            if not _is_unique_violation(exc):
                raise


# ---- Login Service [email & password] -----
def login_user(email: str, password: str):

    response = supabase.auth.sign_in_with_password({
        "email": email,
        "password": password
    })

    if not response.user or not response.session:
        raise HTTPException(
            status_code=401,
            detail="Invalid email or password"
        )
    
    user_id = response.user.id

    # Ensure onboarding is completed
    ensure_profile_exists(user_id, user_email=email)

    return {
        "access_token": response.session.access_token,
        "token_type": "bearer",
        "user": {
            "id": user_id,
            "email": response.user.email
        },
    }
