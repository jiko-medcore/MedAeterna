-- ----- Create Patient and organizations system in Roles -----
-- SYSTEM ROLES (global). Safe on both pre- and post-migration schemas.
-- Fails loudly if multiple global patient rows exist; never promotes, deletes, or
-- reassigns ambiguous duplicates. Note: without a table lock or NULLS NOT DISTINCT
-- constraint (pre-migration), concurrent runs are not serialized.
BEGIN;

DO $$
DECLARE
    v_global_patient_count int;
    v_canonical_count int;
    v_legacy_count int;
    v_sole_id uuid;
BEGIN
    SELECT count(*)
    INTO v_global_patient_count
    FROM public.roles
    WHERE name = 'patient'
      AND organization_id IS NULL;

    IF v_global_patient_count > 1 THEN
        SELECT
            count(*) FILTER (WHERE role_type = 'system'),
            count(*) FILTER (WHERE role_type = 'organization')
        INTO v_canonical_count, v_legacy_count
        FROM public.roles
        WHERE name = 'patient'
          AND organization_id IS NULL;

        RAISE EXCEPTION
            'Conflict: found % global patient role rows (system=%, organization=%) with name=''patient'' and organization_id IS NULL. Refusing to promote, delete, or reassign roles; manual owner-reviewed reconciliation is required.',
            v_global_patient_count, v_canonical_count, v_legacy_count;
    ELSIF v_global_patient_count = 1 THEN
        SELECT id
        INTO v_sole_id
        FROM public.roles
        WHERE name = 'patient'
          AND organization_id IS NULL;

        -- Safe in-place promotion/normalization of the sole global patient row (preserves id and FKs).
        UPDATE public.roles
        SET role_type = 'system',
            is_active = true,
            updated_at = now()
        WHERE id = v_sole_id
          AND (role_type IS DISTINCT FROM 'system' OR is_active IS DISTINCT FROM true);
    ELSE
        INSERT INTO public.roles (name, role_type, organization_id, is_active)
        VALUES ('patient', 'system', NULL, true);
    END IF;
END $$;

INSERT INTO public.roles (name, role_type, organization_id, is_active)
SELECT 'super_admin', 'system', NULL, true
WHERE NOT EXISTS (
    SELECT 1 FROM public.roles r
    WHERE r.name = 'super_admin' AND r.organization_id IS NULL
);

COMMIT;

-- ----- ORGANIZATION ROLES -----
-- insert into roles (name, role_type, organization_id) values
-- ('org_admin', 'organization', '<ORG_ID>'),
-- ('practitioner', 'organization', '<ORG_ID>'),
-- ('staff', 'organization', '<ORG_ID>');
