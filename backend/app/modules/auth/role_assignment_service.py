"""Trusted role-assignment writes for SPEC-02."""

from __future__ import annotations

from typing import Any

from fastapi import HTTPException, status
from postgrest.exceptions import APIError as PostgrestAPIError

from app.core.role_assignment_policy import authorize_role_change
from app.core.role_catalogue import UNMAPPED, classify_role_assignment
from app.core.supabase_admin import supabase_admin


class RoleResolutionError(HTTPException):
    """Explicit role-resolution failure (not found / ambiguous / invalid)."""


def _expected_role_type_for_org(organization_id: str | None) -> str:
    return "system" if organization_id is None else "organization"


def _is_canonically_assignable_role(
    role: dict[str, Any], *, organization_id: str | None
) -> bool:
    """Return True only when the role row is canonically valid for the scope."""
    category = classify_role_assignment(
        role_name=str(role.get("name") or ""),
        role_type=role.get("role_type"),
        organization_id=str(organization_id) if organization_id is not None else None,
        role_organization_id=(
            str(role["organization_id"])
            if role.get("organization_id") is not None
            else None
        ),
        role_is_active=role.get("is_active") is True,
    )
    return category != UNMAPPED


def _find_role(
    role_name: str,
    organization_id: str | None,
    *,
    role_type: str | None = None,
    role_id: str | None = None,
    require_active: bool = True,
) -> dict[str, Any]:
    """Resolve a role by explicit scope/type with safe cardinality handling.

    - organization_id None => global/system role scope (organization_id IS NULL).
    - organization_id set  => organization role scope.
    - role_type defaults to the expected scope type when omitted (backward compat).
    - Returns 404 when no canonically valid role exists.
    - Returns 409 when more than one canonically valid role matches (ambiguous).
    - Never silently selects the first row.
    """
    expected_role_type = role_type or _expected_role_type_for_org(organization_id)

    query = (
        supabase_admin.table("roles")
        .select("id, name, role_type, organization_id, is_active")
    )
    query = query.eq("name", role_name.strip())
    if role_id is not None:
        query = query.eq("id", str(role_id))

    query = query.eq("role_type", expected_role_type)
    if require_active:
        query = query.eq("is_active", True)

    if organization_id is None:
        query = query.is_("organization_id", "null")
    else:
        query = query.eq("organization_id", str(organization_id))

    try:
        result = query.execute()
    except PostgrestAPIError as exc:
        # Defensive: PGRST116 with a multi-row cardinality error means ambiguity;
        # do not misreport a zero-row cardinality error as ambiguous.
        details = (getattr(exc, "details", "") or "").casefold()
        if getattr(exc, "code", None) == "PGRST116" and "rows" in details:
            raise RoleResolutionError(
                status_code=status.HTTP_409_CONFLICT,
                detail="Ambiguous role resolution; multiple roles matched",
            ) from exc
        raise

    rows = result.data or []
    if not isinstance(rows, list):
        rows = [rows]

    # Enforce canonical validity (e.g. legacy org-type patient row with NULL org
    # must never be selected even if present in the DB).
    canonical_rows = [
        row
        for row in rows
        if isinstance(row, dict)
        and _is_canonically_assignable_role(row, organization_id=organization_id)
        and str(row.get("name") or "").strip().casefold() == role_name.strip().casefold()
        and (role_id is None or str(row.get("id")) == str(role_id))
    ]

    if not canonical_rows:
        raise RoleResolutionError(status_code=404, detail="Role not found")
    if len(canonical_rows) > 1:
        raise RoleResolutionError(
            status_code=status.HTTP_409_CONFLICT,
            detail="Ambiguous role resolution; multiple roles matched",
        )
    return canonical_rows[0]


def _validate_target_user(target_user_id: str) -> None:
    try:
        result = supabase_admin.auth.admin.get_user_by_id(str(target_user_id))
    except Exception as exc:
        raise HTTPException(status_code=404, detail="Target user not found") from exc
    if not getattr(result, "user", None):
        raise HTTPException(status_code=404, detail="Target user not found")


def _rpc_change_assignment(
    *,
    actor_id: str | None,
    actor_type: str,
    target_user_id: str,
    role: dict[str, Any],
    organization_id: str | None,
    action: str,
    reason: str | None = None,
) -> dict[str, Any]:
    response = supabase_admin.rpc(
        "change_user_role_assignment",
        {
            "p_user_id": str(target_user_id),
            "p_role_id": str(role["id"]),
            "p_organization_id": (
                str(organization_id) if organization_id is not None else None
            ),
            "p_actor_id": str(actor_id) if actor_id is not None else None,
            "p_actor_type": actor_type,
            "p_action": action,
            "p_reason": (reason or "").strip() or None,
        },
    ).execute()
    result = response.data
    if isinstance(result, list):
        result = result[0] if result else None
    if not isinstance(result, dict):
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Role assignment change did not return a result",
        )
    return result


def _change_assignment(
    *,
    actor_id: str | None,
    actor_type: str,
    target_user_id: str,
    role_name: str,
    organization_id: str | None,
    actor_roles: list[dict[str, Any]],
    action: str,
    reason: str | None = None,
    role_id: str | None = None,
) -> dict[str, Any]:
    # Always resolve canonical role attributes from the DB, even when a trusted
    # caller supplies a pre-validated role_id; never trust a caller-supplied role dict.
    resolved_role = _find_role(role_name, organization_id, role_id=role_id)
    authorize_role_change(
        actor_id=str(actor_id or ""),
        actor_roles=actor_roles,
        target_user_id=str(target_user_id),
        role_name=resolved_role["name"],
        role_type=resolved_role.get("role_type"),
        organization_id=str(organization_id) if organization_id is not None else None,
        role_organization_id=(
            str(resolved_role["organization_id"])
            if resolved_role.get("organization_id") is not None
            else None
        ),
        role_is_active=resolved_role.get("is_active") is True,
        action=action,
        actor_type=actor_type,
    )

    if actor_type == "user":
        _validate_target_user(str(target_user_id))

    return _rpc_change_assignment(
        actor_id=actor_id,
        actor_type=actor_type,
        target_user_id=target_user_id,
        role=resolved_role,
        organization_id=organization_id,
        action=action,
        reason=reason,
    )


def assign_organization_role(
    *,
    actor_id: str,
    actor_roles: list[dict[str, Any]],
    target_user_id: str,
    role_name: str,
    organization_id: str,
    reason: str | None = None,
) -> dict[str, Any]:
    return _change_assignment(
        actor_id=actor_id,
        actor_type="user",
        target_user_id=target_user_id,
        role_name=role_name,
        organization_id=organization_id,
        actor_roles=actor_roles,
        action="assign",
        reason=reason or "Organization role granted by authorized administrator",
    )


def revoke_organization_role(
    *,
    actor_id: str,
    actor_roles: list[dict[str, Any]],
    target_user_id: str,
    role_name: str,
    organization_id: str,
    reason: str,
) -> dict[str, Any]:
    return _change_assignment(
        actor_id=actor_id,
        actor_type="user",
        target_user_id=target_user_id,
        role_name=role_name,
        organization_id=organization_id,
        actor_roles=actor_roles,
        action="revoke",
        reason=reason,
    )


def assign_system_managed_role(
    *,
    actor_id: str,
    actor_roles: list[dict[str, Any]],
    target_user_id: str,
    role_name: str,
    organization_id: str | None,
    reason: str | None = None,
) -> dict[str, Any]:
    return _change_assignment(
        actor_id=actor_id,
        actor_type="user",
        target_user_id=target_user_id,
        role_name=role_name,
        organization_id=organization_id,
        actor_roles=actor_roles,
        action="assign",
        reason=reason or "Role granted through system-administration path",
    )


def revoke_system_managed_role(
    *,
    actor_id: str,
    actor_roles: list[dict[str, Any]],
    target_user_id: str,
    role_name: str,
    organization_id: str | None,
    reason: str,
) -> dict[str, Any]:
    return _change_assignment(
        actor_id=actor_id,
        actor_type="user",
        target_user_id=target_user_id,
        role_name=role_name,
        organization_id=organization_id,
        actor_roles=actor_roles,
        action="revoke",
        reason=reason,
    )


def resolve_canonical_role(
    *,
    role_name: str,
    organization_id: str | None,
    role_type: str | None = None,
    role_id: str | None = None,
) -> dict[str, Any]:
    """Resolve a canonically valid active role or fail with explicit error.

    Intended for trusted onboarding/reconciliation paths that need the role row
    (including id) before deciding whether an assignment already exists.
    """
    return _find_role(
        role_name,
        organization_id,
        role_type=role_type,
        role_id=role_id,
        require_active=True,
    )


def _find_active_assignment(
    *, target_user_id: str, role_id: str, organization_id: str | None
) -> dict[str, Any] | None:
    query = (
        supabase_admin.table("user_roles")
        .select("id, user_id, role_id, organization_id, status")
        .eq("user_id", str(target_user_id))
        .eq("role_id", str(role_id))
        .eq("status", "active")
    )
    if organization_id is None:
        query = query.is_("organization_id", "null")
    else:
        query = query.eq("organization_id", str(organization_id))
    result = query.limit(1).execute()
    rows = result.data or []
    if not isinstance(rows, list):
        rows = [rows]
    return rows[0] if rows else None


def _is_already_active_assignment_error(exc: Exception) -> bool:
    """True only for the RPC's idempotency-conflict condition.

    The DB RPC raises: SQLSTATE 23505, message 'role assignment is already active'.
    We match narrowly to avoid swallowing unrelated unique violations.
    """
    if not isinstance(exc, PostgrestAPIError):
        return False
    code = getattr(exc, "code", None)
    message = (getattr(exc, "message", "") or "").strip().casefold()
    details = (getattr(exc, "details", "") or "").strip().casefold()
    if code != "23505":
        return False
    return (
        "role assignment is already active" in message
        or "role assignment is already active" in details
    )


def assign_onboarding_role(
    *,
    target_user_id: str,
    role_name: str,
    organization_id: str | None,
    actor_id: str | None,
    reason: str,
    role_id: str | None = None,
) -> dict[str, Any]:
    """Only trusted signup/invitation/organization bootstrap code may call this.

    Idempotent: an existing active canonical assignment is treated as success.
    Revoked assignments are reactivated by the RPC lifecycle. Concurrency safety
    relies on the DB RPC/unique index; 23505 "already active" is a no-op.
    A caller may pass an optional pre-validated role_id, but the role is always
    re-resolved through canonical DB lookup before any authorization or RPC call.
    """
    if role_name not in {"patient", "org_admin"}:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This role is not assignable through onboarding",
        )

    resolved_role = resolve_canonical_role(
        role_name=role_name,
        organization_id=organization_id,
        role_id=role_id,
    )

    # Fast-path idempotency check (safe under concurrency because RPC also enforces).
    existing = _find_active_assignment(
        target_user_id=str(target_user_id),
        role_id=str(resolved_role["id"]),
        organization_id=organization_id,
    )
    if existing:
        return {
            "status": "active",
            "action": "noop",
            "user_id": str(target_user_id),
            "role_id": str(resolved_role["id"]),
            "organization_id": (
                str(organization_id) if organization_id is not None else None
            ),
            "assignment": existing,
        }

    authorize_role_change(
        actor_id=str(actor_id or ""),
        actor_roles=[],
        target_user_id=str(target_user_id),
        role_name=resolved_role["name"],
        role_type=resolved_role.get("role_type"),
        organization_id=str(organization_id) if organization_id is not None else None,
        role_organization_id=(
            str(resolved_role["organization_id"])
            if resolved_role.get("organization_id") is not None
            else None
        ),
        role_is_active=resolved_role.get("is_active") is True,
        action="assign",
        actor_type="system",
    )

    try:
        return _rpc_change_assignment(
            actor_id=actor_id,
            actor_type="system",
            target_user_id=target_user_id,
            role=resolved_role,
            organization_id=organization_id,
            action="assign",
            reason=reason,
        )
    except PostgrestAPIError as exc:
        if _is_already_active_assignment_error(exc):
            # Concurrent insert/assign won the race; treat as success.
            existing_after = _find_active_assignment(
                target_user_id=str(target_user_id),
                role_id=str(resolved_role["id"]),
                organization_id=organization_id,
            )
            if not existing_after:
                # Do not claim success if the assignment is no longer active
                # (e.g. concurrent revocation): fail closed.
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="Role assignment state changed concurrently; retry",
                ) from exc
            return {
                "status": "active",
                "action": "noop",
                "user_id": str(target_user_id),
                "role_id": str(resolved_role["id"]),
                "organization_id": (
                    str(organization_id) if organization_id is not None else None
                ),
                "assignment": existing_after,
            }
        raise
