-- ----- Create Patient and organizations system in Roles -----
-- SYSTEM ROLES (global). Idempotent and safe even before the NULL-safe unique
-- constraint is applied (guarded NOT EXISTS prevents duplicate global roles).
update public.roles
set role_type = 'system',
    is_active = true,
    updated_at = now()
where name = 'patient'
  and organization_id is null
  and (role_type is distinct from 'system' or is_active is distinct from true);

insert into public.roles (name, role_type, organization_id, is_active)
select name, 'system', null, true
from (values ('patient'), ('super_admin')) as seed(name)
where not exists (
  select 1 from public.roles r
  where r.name = seed.name and r.organization_id is null
);

-- ----- ORGANIZATION ROLES -----
-- insert into roles (name, role_type, organization_id) values
-- ('org_admin', 'organization', '<ORG_ID>'),
-- ('practitioner', 'organization', '<ORG_ID>'),
-- ('staff', 'organization', '<ORG_ID>');
