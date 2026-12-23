from types import SimpleNamespace
from uuid import uuid4

import pytest
from fastapi import HTTPException
from postgrest.exceptions import APIError as PostgrestAPIError

from app.modules.auth import role_assignment_service as ras
from app.modules.auth import service as auth_service


class _Query:
    def __init__(self, data=None, execute_side_effect=None):
        self._data = data
        self._execute_side_effect = execute_side_effect
        self.filters = []
        self.inserts = []

    def select(self, *_args, **_kwargs):
        return self

    def eq(self, key, value):
        self.filters.append(("eq", key, value))
        return self

    def is_(self, key, value):
        self.filters.append(("is", key, value))
        return self

    def limit(self, _n):
        return self

    def insert(self, payload):
        self.inserts.append(payload)
        return self

    def execute(self):
        if self._execute_side_effect is not None:
            if callable(self._execute_side_effect):
                raise self._execute_side_effect()
            raise self._execute_side_effect
        return SimpleNamespace(data=self._data)


class _TableRouter:
    def __init__(self, table_map):
        self.table_map = table_map

    def table(self, name):
        return self.table_map[name]


def _canonical_patient_role(role_id=None):
    return {
        "id": role_id or str(uuid4()),
        "name": "patient",
        "role_type": "system",
        "organization_id": None,
        "is_active": True,
    }


def _legacy_org_patient_role(role_id=None):
    # Legacy ambiguous row: same name, but invalid scope/type for canonical global patient.
    return {
        "id": role_id or str(uuid4()),
        "name": "patient",
        "role_type": "organization",
        "organization_id": None,
        "is_active": True,
    }


def _org_role(role_id=None, org_id=None, name="practitioner"):
    return {
        "id": role_id or str(uuid4()),
        "name": name,
        "role_type": "organization",
        "organization_id": org_id or str(uuid4()),
        "is_active": True,
    }


def _api_error(code, message, details=None):
    err = {"code": code, "message": message}
    if details is not None:
        err["details"] = details
    return PostgrestAPIError(err)


def test_find_role_returns_canonical_global_system_patient(mocker):
    canonical = _canonical_patient_role()
    admin = mocker.patch.object(ras, "supabase_admin")
    q = _Query(data=[canonical])
    admin.table.return_value = q

    role = ras._find_role("patient", None)

    assert role["id"] == canonical["id"]
    assert role["role_type"] == "system"
    assert role["organization_id"] is None
    assert ("eq", "name", "patient") in q.filters
    assert ("eq", "role_type", "system") in q.filters
    assert ("eq", "is_active", True) in q.filters
    assert ("is", "organization_id", "null") in q.filters


def test_find_role_fails_closed_when_no_patient_role(mocker):
    admin = mocker.patch.object(ras, "supabase_admin")
    admin.table.return_value = _Query(data=[])

    with pytest.raises(HTTPException) as err:
        ras._find_role("patient", None)

    assert err.value.status_code == 404
    assert err.value.detail == "Role not found"


def test_find_role_raises_409_on_ambiguous_patient_rows(mocker):
    admin = mocker.patch.object(ras, "supabase_admin")
    admin.table.return_value = _Query(
        data=[_canonical_patient_role(), _canonical_patient_role()]
    )

    with pytest.raises(HTTPException) as err:
        ras._find_role("patient", None)

    assert err.value.status_code == 409
    assert "Ambiguous role resolution" in err.value.detail


def test_find_role_ignores_legacy_org_type_patient_null_org(mocker):
    # DB may return legacy row; resolver must not select it as canonical global patient.
    admin = mocker.patch.object(ras, "supabase_admin")
    admin.table.return_value = _Query(data=[_legacy_org_patient_role()])

    with pytest.raises(HTTPException) as err:
        ras._find_role("patient", None)

    assert err.value.status_code == 404


def test_find_role_resolves_organization_specific_role_by_scope(mocker):
    org_id = str(uuid4())
    role = _org_role(org_id=org_id, name="practitioner")
    admin = mocker.patch.object(ras, "supabase_admin")
    q = _Query(data=[role])
    admin.table.return_value = q

    resolved = ras._find_role("practitioner", org_id)

    assert resolved["id"] == role["id"]
    assert ("eq", "role_type", "organization") in q.filters
    assert ("eq", "organization_id", org_id) in q.filters


def test_assign_onboarding_role_existing_active_canonical_assignment_is_noop(mocker):
    user_id = str(uuid4())
    role = _canonical_patient_role()
    admin = mocker.patch.object(ras, "supabase_admin")

    existing_assignment = {
        "id": str(uuid4()),
        "user_id": user_id,
        "role_id": role["id"],
        "organization_id": None,
        "status": "active",
    }
    roles_q = _Query(data=[role])
    precheck_q = _Query(data=[existing_assignment])
    admin.table.side_effect = [roles_q, precheck_q]

    result = ras.assign_onboarding_role(
        target_user_id=user_id,
        role_name="patient",
        organization_id=None,
        actor_id=None,
        reason="reconcile",
        role_id=role["id"],
    )

    assert ("eq", "id", role["id"]) in roles_q.filters
    assert ("eq", "role_type", "system") in roles_q.filters
    assert ("is", "organization_id", "null") in roles_q.filters
    assert result["status"] == "active"
    assert result["action"] == "noop"
    admin.rpc.assert_not_called()


def test_assign_onboarding_role_reactivates_revoked_assignment_via_rpc(mocker):
    user_id = str(uuid4())
    role = _canonical_patient_role()
    admin = mocker.patch.object(ras, "supabase_admin")
    admin.table.side_effect = [_Query(data=[role]), _Query(data=[])]  # canonical role, no active assignment

    rpc_query = mocker.Mock()
    rpc_query.execute.return_value = SimpleNamespace(
        data={"status": "active", "action": "reactivated", "role_id": role["id"]}
    )
    admin.rpc.return_value = rpc_query

    result = ras.assign_onboarding_role(
        target_user_id=user_id,
        role_name="patient",
        organization_id=None,
        actor_id=None,
        reason="reconcile",
        role_id=role["id"],
    )

    assert result["action"] == "reactivated"
    admin.rpc.assert_called_once()
    args = admin.rpc.call_args.args
    assert args[0] == "change_user_role_assignment"
    assert args[1]["p_action"] == "assign"
    assert args[1]["p_role_id"] == role["id"]


def test_assign_onboarding_role_handles_23505_already_active_as_success(mocker):
    user_id = str(uuid4())
    role = _canonical_patient_role()
    admin = mocker.patch.object(ras, "supabase_admin")
    # First query (idempotency precheck) sees nothing; post-conflict lookup sees active row.
    precheck_q = _Query(data=[])
    post_q = _Query(
        data=[
            {
                "id": str(uuid4()),
                "user_id": user_id,
                "role_id": role["id"],
                "organization_id": None,
                "status": "active",
            }
        ]
    )
    admin.table.side_effect = [_Query(data=[role]), precheck_q, post_q]

    rpc_query = mocker.Mock()
    rpc_query.execute.side_effect = _api_error(
        "23505", "role assignment is already active"
    )
    admin.rpc.return_value = rpc_query

    result = ras.assign_onboarding_role(
        target_user_id=user_id,
        role_name="patient",
        organization_id=None,
        actor_id=None,
        reason="reconcile",
        role_id=role["id"],
    )

    assert result["action"] == "noop"
    assert result["status"] == "active"


def test_assign_onboarding_role_does_not_swallow_other_db_errors(mocker):
    user_id = str(uuid4())
    role = _canonical_patient_role()
    admin = mocker.patch.object(ras, "supabase_admin")
    admin.table.side_effect = [_Query(data=[role]), _Query(data=[])]

    rpc_query = mocker.Mock()
    rpc_query.execute.side_effect = _api_error("23505", "some other unique violation")
    admin.rpc.return_value = rpc_query

    with pytest.raises(PostgrestAPIError):
        ras.assign_onboarding_role(
            target_user_id=user_id,
            role_name="patient",
            organization_id=None,
            actor_id=None,
            reason="reconcile",
            role_id=role["id"],
        )


def test_ensure_profile_exists_is_idempotent_when_profile_exists(mocker):
    user_id = str(uuid4())
    resolve_mock = mocker.patch.object(auth_service, "resolve_canonical_role")
    assign_mock = mocker.patch.object(auth_service, "assign_onboarding_role")

    admin = mocker.patch.object(auth_service, "supabase_admin")
    admin.table.side_effect = [
        _Query(data=[{"id": user_id}]),
        _Query(data=[{"id": user_id}]),
    ]

    auth_service.ensure_profile_exists(user_id, "u@example.com")
    auth_service.ensure_profile_exists(user_id, "u@example.com")

    assert [call.args[0] for call in admin.table.call_args_list] == ["profiles", "profiles"]
    resolve_mock.assert_not_called()
    assign_mock.assert_not_called()
    admin.rpc.assert_not_called()


def test_ensure_profile_exists_creates_missing_profile_without_assigning_role(mocker):
    user_id = str(uuid4())
    resolve_mock = mocker.patch.object(auth_service, "resolve_canonical_role")
    assign_mock = mocker.patch.object(auth_service, "assign_onboarding_role")

    admin = mocker.patch.object(auth_service, "supabase_admin")
    profile_missing_q = _Query(data=[])
    profile_insert_q = _Query(data=[{"id": user_id}])
    admin.table.side_effect = [profile_missing_q, profile_insert_q]

    auth_service.ensure_profile_exists(user_id, "u@example.com")

    assert profile_insert_q.inserts == [{"id": user_id, "email": "u@example.com"}]
    assert [call.args[0] for call in admin.table.call_args_list] == ["profiles", "profiles"]
    resolve_mock.assert_not_called()
    assign_mock.assert_not_called()
    admin.rpc.assert_not_called()


def test_ensure_profile_exists_tolerates_profile_unique_race(mocker):
    user_id = str(uuid4())
    resolve_mock = mocker.patch.object(auth_service, "resolve_canonical_role")
    assign_mock = mocker.patch.object(auth_service, "assign_onboarding_role")

    admin = mocker.patch.object(auth_service, "supabase_admin")
    profile_missing_q = _Query(data=[])
    profile_insert_q = _Query(
        data=None,
        execute_side_effect=_api_error("23505", "duplicate key value violates unique constraint"),
    )
    admin.table.side_effect = [profile_missing_q, profile_insert_q]

    auth_service.ensure_profile_exists(user_id, "u@example.com")

    assert [call.args[0] for call in admin.table.call_args_list] == ["profiles", "profiles"]
    resolve_mock.assert_not_called()
    assign_mock.assert_not_called()
    admin.rpc.assert_not_called()


def test_signup_user_success_assigns_canonical_role_and_no_rollback(mocker):
    user_id = str(uuid4())
    role = _canonical_patient_role()
    mocker.patch.object(auth_service, "resolve_canonical_role", return_value=role)

    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_up.return_value = SimpleNamespace(
        session=SimpleNamespace(access_token="tok"),
        user=SimpleNamespace(id=user_id),
    )

    admin = mocker.patch.object(auth_service, "supabase_admin")
    profile_insert_q = _Query(data=[{"id": user_id}])
    admin.table.return_value = profile_insert_q

    assign_mock = mocker.patch.object(
        auth_service, "assign_onboarding_role", return_value={"status": "active"}
    )

    result = auth_service.signup_user("new@example.com", "pw")

    assert result == {"status": "success", "user_id": user_id}
    assert profile_insert_q.inserts == [{"id": user_id, "email": "new@example.com"}]
    assign_mock.assert_called_once()
    assert assign_mock.call_args.kwargs["role_id"] == role["id"]
    admin.auth.admin.delete_user.assert_not_called()


def test_signup_user_without_session_fails_closed_on_role_assignment_and_rollback(mocker):
    """Without a session, sign_up() cannot prove new-account ownership; fail closed."""
    user_id = str(uuid4())
    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_up.return_value = SimpleNamespace(
        session=None,
        user=SimpleNamespace(id=user_id, identities=[SimpleNamespace(id="id-1")]),
    )

    admin = mocker.patch.object(auth_service, "supabase_admin")
    resolve_mock = mocker.patch.object(auth_service, "resolve_canonical_role")
    assign_mock = mocker.patch.object(auth_service, "assign_onboarding_role")

    result = auth_service.signup_user("new@example.com", "pw")

    assert result == {
        "status": "pending_verification",
        "message": "Check your email to confirm account",
    }
    resolve_mock.assert_not_called()
    assign_mock.assert_not_called()
    admin.table.assert_not_called()
    admin.auth.admin.delete_user.assert_not_called()


@pytest.mark.parametrize(
    "case_name,user_obj,session_obj",
    [
        (
            "duplicate_confirmed_obfuscated",
            SimpleNamespace(id=str(uuid4()), identities=[], email_confirmed_at="2026-01-01T00:00:00Z"),
            None,
        ),
        (
            "duplicate_unconfirmed_existing",
            SimpleNamespace(id=str(uuid4()), identities=[SimpleNamespace(id="id-1")], email_confirmed_at=None),
            None,
        ),
        (
            "duplicate_user_id_without_session",
            SimpleNamespace(id=str(uuid4())),
            None,
        ),
        (
            "session_without_access_token",
            SimpleNamespace(id=str(uuid4())),
            SimpleNamespace(access_token=None),
        ),
    ],
)
def test_signup_user_duplicate_or_unproven_ownership_never_assigns_role_or_deletes_user(
    mocker, case_name, user_obj, session_obj
):
    """Duplicate/unproven responses must never convert existing accounts or call delete_user."""
    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_up.return_value = SimpleNamespace(session=session_obj, user=user_obj)

    admin = mocker.patch.object(auth_service, "supabase_admin")
    resolve_mock = mocker.patch.object(auth_service, "resolve_canonical_role")
    assign_mock = mocker.patch.object(auth_service, "assign_onboarding_role")

    result = auth_service.signup_user(f"{case_name}@example.com", "pw")

    assert result["status"] == "pending_verification"
    resolve_mock.assert_not_called()
    assign_mock.assert_not_called()
    admin.table.assert_not_called()
    admin.auth.admin.delete_user.assert_not_called()


@pytest.mark.parametrize("auth_user", [None, SimpleNamespace(id=None), SimpleNamespace(id="")])
def test_signup_user_fails_closed_when_auth_user_id_missing(mocker, auth_user):
    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_up.return_value = SimpleNamespace(session=None, user=auth_user)

    admin = mocker.patch.object(auth_service, "supabase_admin")
    resolve_mock = mocker.patch.object(auth_service, "resolve_canonical_role")
    assign_mock = mocker.patch.object(auth_service, "assign_onboarding_role")

    with pytest.raises(HTTPException) as err:
        auth_service.signup_user("new@example.com", "pw")

    assert err.value.status_code == 500
    assert err.value.detail == "Signup failed"
    resolve_mock.assert_not_called()
    assign_mock.assert_not_called()
    admin.table.assert_not_called()
    admin.auth.admin.delete_user.assert_not_called()


def test_signup_user_rolls_back_when_patient_role_missing_with_verified_session(mocker):
    user_id = str(uuid4())
    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_up.return_value = SimpleNamespace(
        session=SimpleNamespace(access_token="tok"),
        user=SimpleNamespace(id=user_id),
    )

    mocker.patch.object(
        auth_service,
        "resolve_canonical_role",
        side_effect=HTTPException(status_code=404, detail="Role not found"),
    )
    assign_mock = mocker.patch.object(auth_service, "assign_onboarding_role")
    admin = mocker.patch.object(auth_service, "supabase_admin")

    with pytest.raises(HTTPException) as err:
        auth_service.signup_user("new@example.com", "pw")

    assert err.value.status_code == 404
    assign_mock.assert_not_called()
    admin.table.assert_not_called()
    admin.auth.admin.delete_user.assert_called_once_with(user_id)


def test_signup_user_rolls_back_on_profile_insert_failure_with_verified_session(mocker):
    user_id = str(uuid4())
    role = _canonical_patient_role()
    mocker.patch.object(auth_service, "resolve_canonical_role", return_value=role)

    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_up.return_value = SimpleNamespace(
        session=SimpleNamespace(access_token="tok"),
        user=SimpleNamespace(id=user_id),
    )

    admin = mocker.patch.object(auth_service, "supabase_admin")
    admin.table.return_value = _Query(
        data=None,
        execute_side_effect=RuntimeError("db write error"),
    )
    assign_mock = mocker.patch.object(auth_service, "assign_onboarding_role")

    with pytest.raises(HTTPException) as err:
        auth_service.signup_user("new@example.com", "pw")

    assert err.value.status_code == 500
    assign_mock.assert_not_called()
    admin.auth.admin.delete_user.assert_called_once_with(user_id)


def test_signup_user_rollback_failure_does_not_mask_original_error(mocker):
    user_id = str(uuid4())
    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_up.return_value = SimpleNamespace(
        session=SimpleNamespace(access_token="tok"),
        user=SimpleNamespace(id=user_id),
    )
    mocker.patch.object(
        auth_service,
        "resolve_canonical_role",
        side_effect=HTTPException(status_code=409, detail="Ambiguous role resolution"),
    )
    admin = mocker.patch.object(auth_service, "supabase_admin")
    admin.auth.admin.delete_user.side_effect = RuntimeError("admin delete failed")

    with pytest.raises(HTTPException) as err:
        auth_service.signup_user("new@example.com", "pw")

    assert err.value.status_code == 409
    admin.auth.admin.delete_user.assert_called_once_with(user_id)


def test_signup_user_rolls_back_newly_created_user_on_real_onboarding_failure(mocker):
    user_id = str(uuid4())
    role = _canonical_patient_role()
    mocker.patch.object(auth_service, "resolve_canonical_role", return_value=role)

    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_up.return_value = SimpleNamespace(
        session=SimpleNamespace(access_token="tok"),
        user=SimpleNamespace(id=user_id),
    )

    admin = mocker.patch.object(auth_service, "supabase_admin")
    profile_insert_q = _Query(data=[{"id": user_id}])
    admin.table.return_value = profile_insert_q

    mocker.patch.object(
        auth_service,
        "assign_onboarding_role",
        side_effect=HTTPException(status_code=409, detail="Ambiguous role resolution"),
    )

    with pytest.raises(HTTPException) as err:
        auth_service.signup_user("new@example.com", "pw")

    assert err.value.status_code == 409
    admin.auth.admin.delete_user.assert_called_once_with(user_id)


def test_signup_user_does_not_delete_account_when_assignment_is_already_active_noop(mocker):
    """Already-active assignment must be treated as success; no destructive rollback."""
    user_id = str(uuid4())
    role = _canonical_patient_role()
    mocker.patch.object(auth_service, "resolve_canonical_role", return_value=role)

    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_up.return_value = SimpleNamespace(
        session=SimpleNamespace(access_token="tok"),
        user=SimpleNamespace(id=user_id),
    )

    admin = mocker.patch.object(auth_service, "supabase_admin")
    admin.table.return_value = _Query(data=[{"id": user_id}])

    # This is the idempotent outcome from assign_onboarding_role.
    mocker.patch.object(
        auth_service,
        "assign_onboarding_role",
        return_value={"status": "active", "action": "noop"},
    )

    result = auth_service.signup_user("new@example.com", "pw")

    assert result["status"] == "success"
    admin.auth.admin.delete_user.assert_not_called()


def test_login_user_success_and_reconciliation(mocker):
    user_id = str(uuid4())
    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_in_with_password.return_value = SimpleNamespace(
        user=SimpleNamespace(id=user_id, email="u@example.com"),
        session=SimpleNamespace(access_token="access-token"),
    )
    ensure_mock = mocker.patch.object(auth_service, "ensure_profile_exists")

    result = auth_service.login_user("u@example.com", "pw")

    assert result["access_token"] == "access-token"
    assert result["user"]["id"] == user_id
    ensure_mock.assert_called_once_with(user_id, user_email="u@example.com")


def test_login_user_invalid_credentials(mocker):
    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_in_with_password.return_value = SimpleNamespace(user=None, session=None)

    with pytest.raises(HTTPException) as err:
        auth_service.login_user("u@example.com", "bad")

    assert err.value.status_code == 401


def test_repeated_auth_me_calls_are_idempotent(mocker):
    """Simulate /auth/me endpoint logic: ensure_profile_exists then return user."""
    from app.modules.auth import router as auth_router

    user = {"id": str(uuid4()), "email": "u@example.com"}
    ensure_mock = mocker.patch.object(auth_router, "ensure_profile_exists")

    first = auth_router.me(current_user=user)
    second = auth_router.me(current_user=user)

    assert first == user
    assert second == user
    assert ensure_mock.call_count == 2
    ensure_mock.assert_called_with(user["id"], user["email"])


def test_concurrent_onboarding_both_succeed_when_one_sees_already_active_race(mocker):
    """Two concurrent onboarding attempts: first inserts, second hits 23505 already-active."""
    user_id = str(uuid4())
    role = _canonical_patient_role()
    admin = mocker.patch.object(ras, "supabase_admin")

    # Each call does: canonical role lookup, precheck (no active), then RPC.
    # Second RPC raises 23505; then post-check finds active.
    precheck_1 = _Query(data=[])
    precheck_2 = _Query(data=[])
    postcheck_2 = _Query(
        data=[{"id": str(uuid4()), "user_id": user_id, "role_id": role["id"], "organization_id": None, "status": "active"}]
    )
    admin.table.side_effect = [_Query(data=[role]), precheck_1, _Query(data=[role]), precheck_2, postcheck_2]

    rpc_ok = mocker.Mock()
    rpc_ok.execute.return_value = SimpleNamespace(data={"status": "active", "action": "assigned"})
    rpc_conflict = mocker.Mock()
    rpc_conflict.execute.side_effect = _api_error("23505", "role assignment is already active")
    admin.rpc.side_effect = [rpc_ok, rpc_conflict]

    r1 = ras.assign_onboarding_role(
        target_user_id=user_id, role_name="patient", organization_id=None, actor_id=None, reason="r1", role_id=role["id"]
    )
    r2 = ras.assign_onboarding_role(
        target_user_id=user_id, role_name="patient", organization_id=None, actor_id=None, reason="r2", role_id=role["id"]
    )

    assert r1["status"] == "active"
    assert r2["status"] == "active"
    assert r2["action"] == "noop"


def test_assign_onboarding_role_rejects_forged_role_id_for_super_admin(mocker):
    """A caller-supplied role_id cannot escalate beyond the canonical patient role."""
    user_id = str(uuid4())
    super_admin = {
        "id": str(uuid4()),
        "name": "super_admin",
        "role_type": "system",
        "organization_id": None,
        "is_active": True,
    }
    admin = mocker.patch.object(ras, "supabase_admin")
    q = _Query(data=[super_admin])
    admin.table.return_value = q

    with pytest.raises(HTTPException) as err:
        ras.assign_onboarding_role(
            target_user_id=user_id,
            role_name="patient",
            organization_id=None,
            actor_id=None,
            reason="attempted escalation",
            role_id=super_admin["id"],
        )

    assert err.value.status_code == 404
    assert ("eq", "name", "patient") in q.filters
    assert ("eq", "id", super_admin["id"]) in q.filters
    admin.rpc.assert_not_called()


def test_assign_onboarding_role_rejects_forged_role_dict(mocker):
    user_id = str(uuid4())
    admin = mocker.patch.object(ras, "supabase_admin")

    with pytest.raises(TypeError):
        ras.assign_onboarding_role(
            target_user_id=user_id,
            role_name="patient",
            organization_id=None,
            actor_id=None,
            reason="attempted forged role dict",
            role=_canonical_patient_role(),
        )
    admin.rpc.assert_not_called()


def test_assign_onboarding_role_org_admin_requires_org_scope(mocker):
    user_id = str(uuid4())
    org_id = str(uuid4())
    role = _org_role(role_id=str(uuid4()), org_id=org_id, name="org_admin")
    admin = mocker.patch.object(ras, "supabase_admin")
    roles_q = _Query(data=[role])
    precheck_q = _Query(data=[])
    admin.table.side_effect = [roles_q, precheck_q]
    rpc_query = mocker.Mock()
    rpc_query.execute.return_value = SimpleNamespace(data={"status": "active", "action": "assigned"})
    admin.rpc.return_value = rpc_query

    result = ras.assign_onboarding_role(
        target_user_id=user_id,
        role_name="org_admin",
        organization_id=org_id,
        actor_id=None,
        reason="organization bootstrap",
        role_id=role["id"],
    )

    assert result["status"] == "active"
    assert ("eq", "organization_id", org_id) in roles_q.filters
    assert ("eq", "role_type", "organization") in roles_q.filters
    assert admin.rpc.call_args.args[1]["p_organization_id"] == org_id
    assert admin.rpc.call_args.args[1]["p_role_id"] == role["id"]


@pytest.mark.parametrize(
    "account_category",
    ["staff", "practitioner", "org_admin", "system_admin", "existing_patient"],
)
def test_login_user_reconciles_profile_without_assigning_patient_role(mocker, account_category):
    user_id = str(uuid4())
    email = f"{account_category}@example.com"
    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_in_with_password.return_value = SimpleNamespace(
        user=SimpleNamespace(id=user_id, email=email),
        session=SimpleNamespace(access_token="access-token"),
    )
    admin = mocker.patch.object(auth_service, "supabase_admin")
    admin.table.return_value = _Query(data=[{"id": user_id}])
    resolve_mock = mocker.patch.object(auth_service, "resolve_canonical_role")
    assign_mock = mocker.patch.object(auth_service, "assign_onboarding_role")

    result = auth_service.login_user(email, "pw")

    assert result["access_token"] == "access-token"
    assert result["user"]["id"] == user_id
    assert [call.args[0] for call in admin.table.call_args_list] == ["profiles"]
    resolve_mock.assert_not_called()
    assign_mock.assert_not_called()
    admin.rpc.assert_not_called()


@pytest.mark.parametrize(
    "account_category",
    ["staff", "practitioner", "org_admin", "system_admin", "existing_patient"],
)
def test_auth_me_reconciles_profile_without_assigning_patient_role(mocker, account_category):
    from app.modules.auth import router as auth_router

    user_id = str(uuid4())
    user = {"id": user_id, "email": f"{account_category}@example.com"}
    admin = mocker.patch.object(auth_service, "supabase_admin")
    admin.table.return_value = _Query(data=[{"id": user_id}])
    resolve_mock = mocker.patch.object(auth_service, "resolve_canonical_role")
    assign_mock = mocker.patch.object(auth_service, "assign_onboarding_role")

    first = auth_router.me(current_user=user)
    second = auth_router.me(current_user=user)

    assert first == user
    assert second == user
    assert [call.args[0] for call in admin.table.call_args_list] == ["profiles", "profiles"]
    resolve_mock.assert_not_called()
    assign_mock.assert_not_called()
    admin.rpc.assert_not_called()


def test_signup_fails_closed_on_ambiguous_patient_role_while_login_still_succeeds(mocker):
    """Ambiguous patient role resolution must fail signup before writes, while login only reconciles profile."""
    user_id = str(uuid4())
    client = mocker.patch.object(auth_service, "supabase")
    client.auth.sign_up.return_value = SimpleNamespace(
        session=SimpleNamespace(access_token="tok"), user=SimpleNamespace(id=user_id)
    )
    client.auth.sign_in_with_password.return_value = SimpleNamespace(
        user=SimpleNamespace(id=user_id, email="u@example.com"),
        session=SimpleNamespace(access_token="tok"),
    )
    mocker.patch.object(
        auth_service,
        "resolve_canonical_role",
        side_effect=HTTPException(status_code=409, detail="Ambiguous role resolution; multiple roles matched"),
    )
    admin = mocker.patch.object(auth_service, "supabase_admin")

    with pytest.raises(HTTPException) as err:
        auth_service.signup_user("u@example.com", "pw")
    assert err.value.status_code == 409
    admin.table.assert_not_called()
    admin.auth.admin.delete_user.assert_called_once_with(user_id)

    admin.table.return_value = _Query(data=[{"id": user_id}])
    result = auth_service.login_user("u@example.com", "pw")
    assert result["access_token"] == "tok"
    assert [call.args[0] for call in admin.table.call_args_list] == ["profiles"]
