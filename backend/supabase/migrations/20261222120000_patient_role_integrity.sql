-- Patient role integrity: dedupe global patient role + NULL-safe role uniqueness
-- Context (production incident, 2026):
--   - legacy  role: name='patient', role_type='organization', organization_id IS NULL, is_active=true
--   - canonical role: name='patient', role_type='system',      organization_id IS NULL, is_active=true
--   - legacy held role_permissions (read_patient_summary, view_patient); canonical held none.
--   - user_roles had 0 rows referencing either at investigation time; role_assignment_audit is append-only.
--   - roles_name_org_unique UNIQUE (name, organization_id) is NOT NULL-safe in Postgres (NULLs != NULL).
--
-- This migration is idempotent and fails safely on unexpected state. It does NOT hardcode production UUIDs;
-- it identifies rows by verified attributes. An optional UUID assertion is guarded so clean installs pass.
--
-- Forward-only migration. Rollback SQL is provided in the delivery report (do NOT auto-run).

BEGIN;

-- Avoid blocking production writers indefinitely while serializing role changes.
SET LOCAL lock_timeout = '10s';

-- Serialize with other role/assignment writers.
LOCK TABLE public.roles IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE public.role_permissions IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE public.user_roles IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE public.permissions IN SHARE ROW EXCLUSIVE MODE;

DO $$
DECLARE
    v_pg_major int;
    v_canonical_id uuid;
    v_canonical_count int;
    v_legacy_id uuid;
    v_legacy_count int;
    v_conflict_count int;
    v_perm_name text;
    v_required_perms text[] := ARRAY['read_patient_summary', 'view_patient'];
    v_has_nulls_not_distinct bool;
    v_constraint_def text;
BEGIN
    SELECT current_setting('server_version_num')::int / 10000 INTO v_pg_major;
    IF v_pg_major < 15 THEN
        RAISE EXCEPTION 'patient_role_integrity requires PostgreSQL 15+ for UNIQUE NULLS NOT DISTINCT (found major=%)', v_pg_major;
    END IF;

    ---------------------------------------------------------------------------
    -- 1) Locate candidate rows by attributes (NOT by hardcoded production IDs).
    ---------------------------------------------------------------------------
    SELECT count(*), (array_agg(id ORDER BY created_at, id))[1]
    INTO v_canonical_count, v_canonical_id
    FROM public.roles
    WHERE name = 'patient'
      AND role_type = 'system'
      AND organization_id IS NULL;

    IF v_canonical_count > 1 THEN
        RAISE EXCEPTION 'Unsafe state: found % canonical global system patient roles (name=patient, role_type=system, organization_id IS NULL). Manual reconciliation required.', v_canonical_count;
    END IF;

    SELECT count(*), (array_agg(id ORDER BY created_at, id))[1]
    INTO v_legacy_count, v_legacy_id
    FROM public.roles
    WHERE name = 'patient'
      AND role_type = 'organization'
      AND organization_id IS NULL;

    IF v_legacy_count > 1 THEN
        RAISE EXCEPTION 'Unsafe state: found % legacy global patient roles (name=patient, role_type=organization, organization_id IS NULL). Manual reconciliation required.', v_legacy_count;
    END IF;

    -- Guarded production UUID assertion (informational only when rows exist; does not block clean installs).
    -- Known production canonical: 42247c97-b8c9-40b2-9f65-b2fbeb45a6ea
    -- Known production legacy:    f1eb086c-0224-452a-8b40-57b50f3de241
    IF v_canonical_id IS NOT NULL AND v_legacy_id IS NOT NULL THEN
        IF v_canonical_id <> '42247c97-b8c9-40b2-9f65-b2fbeb45a6ea'::uuid
           OR v_legacy_id <> 'f1eb086c-0224-452a-8b40-57b50f3de241'::uuid THEN
            RAISE NOTICE 'patient_role_integrity: canonical/legacy IDs differ from known production incident IDs (expected only on non-prod or already-remediated envs). canonical=%, legacy=%', v_canonical_id, v_legacy_id;
        END IF;
    END IF;

    -- Fail if there is any other global patient-named row in an unexpected shape.
    IF EXISTS (
        SELECT 1 FROM public.roles
        WHERE name = 'patient'
          AND organization_id IS NULL
          AND NOT (
              (role_type = 'system' AND id = v_canonical_id)
              OR (role_type = 'organization' AND id = v_legacy_id)
          )
    ) THEN
        RAISE EXCEPTION 'Unsafe state: unexpected global patient role row(s) exist (not the verified canonical/legacy shapes). Manual reconciliation required.';
    END IF;

    ---------------------------------------------------------------------------
    -- 2) Migrate dependencies from legacy -> canonical (only when both exist).
    ---------------------------------------------------------------------------
    IF v_legacy_id IS NOT NULL AND v_canonical_id IS NOT NULL THEN
        -- Sanity: canonical must be active system global role.
        IF EXISTS (
            SELECT 1 FROM public.roles
            WHERE id = v_canonical_id
              AND (name <> 'patient' OR role_type <> 'system' OR organization_id IS NOT NULL OR is_active IS DISTINCT FROM true)
        ) THEN
            RAISE EXCEPTION 'Unsafe state: canonical patient role % does not have expected attributes (patient/system/global/active).', v_canonical_id;
        END IF;

        -- Move role_permissions. role_permissions_pkey is (role_id, permission_id) so ON CONFLICT uses those columns.
        INSERT INTO public.role_permissions (role_id, permission_id)
        SELECT v_canonical_id, rp.permission_id
        FROM public.role_permissions rp
        WHERE rp.role_id = v_legacy_id
        ON CONFLICT (role_id, permission_id) DO NOTHING;

        -- Fail if any user_roles reference to legacy would conflict with an existing canonical assignment
        -- under the NULLS NOT DISTINCT identity (user_id, role_id, organization_id).
        SELECT count(*)
        INTO v_conflict_count
        FROM public.user_roles ur_legacy
        JOIN public.user_roles ur_canonical
          ON ur_canonical.user_id = ur_legacy.user_id
         AND ur_canonical.role_id = v_canonical_id
         AND ur_canonical.organization_id IS NOT DISTINCT FROM ur_legacy.organization_id
        WHERE ur_legacy.role_id = v_legacy_id;

        IF v_conflict_count > 0 THEN
            RAISE EXCEPTION 'Unsafe state: % user_roles row(s) for legacy patient role conflict with existing canonical patient role assignments. Manual reconciliation required.', v_conflict_count;
        END IF;

        -- Re-point user_roles rows to canonical. This preserves row IDs/history columns;
        -- role_assignment_audit is append-only and is NOT rewritten (historical rows keep
        -- the legacy role_id for lineage; reporting consumers must treat it as historical).
        UPDATE public.user_roles
        SET role_id = v_canonical_id
        WHERE role_id = v_legacy_id;

        -- If any user_roles still reference legacy (should be none), fail.
        IF EXISTS (SELECT 1 FROM public.user_roles WHERE role_id = v_legacy_id) THEN
            RAISE EXCEPTION 'Unsafe state: user_roles still reference legacy patient role % after migration attempt.', v_legacy_id;
        END IF;

        -- Remove legacy permission mappings then delete the legacy role row.
        DELETE FROM public.role_permissions WHERE role_id = v_legacy_id;
        DELETE FROM public.roles WHERE id = v_legacy_id;

        RAISE NOTICE 'patient_role_integrity: migrated dependencies and deleted legacy global patient role % (canonical=%).', v_legacy_id, v_canonical_id;

    ELSIF v_legacy_id IS NOT NULL AND v_canonical_id IS NULL THEN
        -- Only legacy exists: promote it in-place to canonical system role (keeps role_id stable, preserves audit FKs/references).
        -- This is safer than deleting a row that may be referenced by audit/history.
        UPDATE public.roles
        SET role_type = 'system',
            is_active = true,
            name = 'patient',
            organization_id = NULL,
            updated_at = now()
        WHERE id = v_legacy_id
          AND name = 'patient'
          AND role_type = 'organization'
          AND organization_id IS NULL;

        v_canonical_id := v_legacy_id;
        v_legacy_id := NULL;
        RAISE NOTICE 'patient_role_integrity: promoted sole legacy global patient role % to canonical system role.', v_canonical_id;

    ELSIF v_canonical_id IS NOT NULL AND v_legacy_id IS NULL THEN
        RAISE NOTICE 'patient_role_integrity: no legacy global patient role found; canonical role % already present.', v_canonical_id;
    ELSE
        RAISE NOTICE 'patient_role_integrity: no global patient role found; canonical role will be seeded below.';
    END IF;

    ---------------------------------------------------------------------------
    -- 3) NULL-safe uniqueness for roles(name, organization_id).
    ---------------------------------------------------------------------------
    -- Replace old UNIQUE constraint/index (NOT NULL-safe for organization_id NULL) with NULLS NOT DISTINCT.
    -- Keep name roles_name_org_unique for compatibility with existing code/docs.
    SELECT pg_get_constraintdef(c.oid)
    INTO v_constraint_def
    FROM pg_constraint c
    JOIN pg_class t ON t.oid = c.conrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
    WHERE n.nspname = 'public'
      AND t.relname = 'roles'
      AND c.conname = 'roles_name_org_unique'
      AND c.contype = 'u';

    v_has_nulls_not_distinct := (v_constraint_def ILIKE '%NULLS NOT DISTINCT%');

    IF NOT v_has_nulls_not_distinct THEN
        ALTER TABLE public.roles DROP CONSTRAINT IF EXISTS roles_name_org_unique;

        -- Also drop a standalone index with the same name if it existed without a constraint.
        IF EXISTS (
            SELECT 1 FROM pg_class i
            JOIN pg_namespace n ON n.oid = i.relnamespace
            WHERE n.nspname = 'public' AND i.relname = 'roles_name_org_unique' AND i.relkind = 'i'
        ) THEN
            EXECUTE 'DROP INDEX IF EXISTS public.roles_name_org_unique';
        END IF;

        ALTER TABLE public.roles
            ADD CONSTRAINT roles_name_org_unique
            UNIQUE NULLS NOT DISTINCT (name, organization_id);

        RAISE NOTICE 'patient_role_integrity: replaced roles_name_org_unique with NULLS NOT DISTINCT constraint.';
    ELSE
        RAISE NOTICE 'patient_role_integrity: roles_name_org_unique already NULLS NOT DISTINCT.';
    END IF;

    -- Defensive: if any duplicate global patient rows still exist, fail loudly before commit.
    IF (
        SELECT count(*)
        FROM public.roles
        WHERE name = 'patient' AND organization_id IS NULL
    ) > 1 THEN
        RAISE EXCEPTION 'Unsafe state: multiple global patient roles remain after remediation; aborting.';
    END IF;

    ---------------------------------------------------------------------------
    -- 4) Ensure canonical global system patient role exists (clean install / post-constraint seed).
    ---------------------------------------------------------------------------
    SELECT id INTO v_canonical_id
    FROM public.roles
    WHERE name = 'patient'
      AND role_type = 'system'
      AND organization_id IS NULL
    LIMIT 1;

    IF v_canonical_id IS NULL THEN
        INSERT INTO public.roles (name, role_type, organization_id, is_active)
        VALUES ('patient', 'system', NULL, true)
        ON CONFLICT (name, organization_id) DO UPDATE
            SET role_type = EXCLUDED.role_type,
                is_active = true,
                updated_at = now()
        RETURNING id INTO v_canonical_id;

        RAISE NOTICE 'patient_role_integrity: seeded canonical global system patient role %.', v_canonical_id;
    ELSE
        -- Normalize canonical row (idempotent).
        UPDATE public.roles
        SET role_type = 'system',
            is_active = true,
            updated_at = now()
        WHERE id = v_canonical_id
          AND (role_type IS DISTINCT FROM 'system' OR is_active IS DISTINCT FROM true);
    END IF;

    -- Ensure required permissions exist (idempotent) and are mapped to canonical patient role.
    -- On production this preserves the two mappings migrated from the legacy role; on clean
    -- installs it seeds the documented baseline patient permissions.
    FOREACH v_perm_name IN ARRAY v_required_perms LOOP
        INSERT INTO public.permissions (name, description)
        SELECT v_perm_name, 'Auto-seeded by patient_role_integrity migration'
        WHERE NOT EXISTS (SELECT 1 FROM public.permissions WHERE name = v_perm_name);

        INSERT INTO public.role_permissions (role_id, permission_id)
        SELECT v_canonical_id, p.id
        FROM public.permissions p
        WHERE p.name = v_perm_name
        ON CONFLICT (role_id, permission_id) DO NOTHING;
    END LOOP;

    ---------------------------------------------------------------------------
    -- 5) Final assertions.
    ---------------------------------------------------------------------------
    IF (
        SELECT count(*) FROM public.roles
        WHERE name = 'patient' AND organization_id IS NULL
    ) <> 1 THEN
        RAISE EXCEPTION 'Postcondition failed: expected exactly 1 global patient role.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.roles
        WHERE id = v_canonical_id
          AND name = 'patient'
          AND role_type = 'system'
          AND organization_id IS NULL
          AND is_active = true
    ) THEN
        RAISE EXCEPTION 'Postcondition failed: canonical global system patient role missing or malformed.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM unnest(v_required_perms) AS req(name)
        LEFT JOIN public.permissions p ON p.name = req.name
        LEFT JOIN public.role_permissions rp ON rp.permission_id = p.id AND rp.role_id = v_canonical_id
        WHERE p.id IS NULL OR rp.role_id IS NULL
    ) THEN
        RAISE EXCEPTION 'Postcondition failed: canonical patient role is missing required permission mappings (%).', array_to_string(v_required_perms, ', ');
    END IF;

    RAISE NOTICE 'patient_role_integrity: OK (canonical_patient_role_id=%).', v_canonical_id;
END $$;

COMMIT;

-- Verification (read-only). Safe to run manually after apply:
-- SELECT id, name, role_type, organization_id, is_active, created_at
-- FROM public.roles
-- WHERE name = 'patient' AND organization_id IS NULL
-- ORDER BY created_at, id;
--
-- SELECT conname, pg_get_constraintdef(c.oid)
-- FROM pg_constraint c JOIN pg_class t ON t.oid=c.conrelid JOIN pg_namespace n ON n.oid=t.relnamespace
-- WHERE n.nspname='public' AND t.relname='roles' AND conname='roles_name_org_unique';
--
-- SELECT p.name
-- FROM public.role_permissions rp
-- JOIN public.roles r ON r.id = rp.role_id
-- JOIN public.permissions p ON p.id = rp.permission_id
-- WHERE r.name='patient' AND r.role_type='system' AND r.organization_id IS NULL
-- ORDER BY p.name;
--
-- -- Expect exactly 1 row, role_type=system, is_active=true, and permissions include read_patient_summary/view_patient.
