-- Add system patient role (idempotent, safe on both pre- and post-migration schemas).
-- Canonical global patient role: name='patient', role_type='system', organization_id IS NULL.
-- Promotion first keeps any existing role_id (and its references) stable.
update public.roles
set role_type = 'system',
    is_active = true,
    updated_at = now()
where name = 'patient'
  and organization_id is null
  and (role_type is distinct from 'system' or is_active is distinct from true);

insert into public.roles (name, role_type, organization_id, is_active)
select 'patient', 'system', null, true
where not exists (
  select 1 from public.roles
  where name = 'patient' and organization_id is null
);
