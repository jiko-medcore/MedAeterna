-- Legacy role seed. Guarded per-name to avoid creating duplicate global
-- (organization_id IS NULL) roles; prefer the migration and
-- sql/inset_system_to_roles.sql for canonical system role seeding.
insert into roles (name, role_type, organization_id, is_active)
select seed.name, 'organization', null, true
-- 'patient' is intentionally excluded: its canonical global role is role_type='system'
-- and is seeded by sql/inset_system_to_roles.sql / the patient_role_integrity migration.
from (values ('admin'), ('doctor'), ('clinician')) as seed(name)
where not exists (
  select 1 from roles r
  where r.name = seed.name and r.organization_id is null
);
