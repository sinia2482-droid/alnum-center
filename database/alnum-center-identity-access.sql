-- ALNUM CENTER · UNIFIED IDENTITY & ACCESS FOUNDATION
-- DRAFT ONLY: NOT applied to Supabase.
-- One account can hold multiple approved roles across the four ALNUM units.
-- This draft is additive: it does not alter existing student, payment, order,
-- localStorage, or legacy unit-admin data.
-- No signup trigger is installed here. Auth signup/profile integration is a
-- separate implementation step after the live Supabase schema is reviewed.
-- Never expose a Supabase service_role key in browser/PWA code.

create extension if not exists pgcrypto;

-- Central authority: only users listed here can approve/reject role requests.
create table if not exists public.alnum_center_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create or replace function public.alnum_center_is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $alnum_admin$
  select exists (
    select 1
    from public.alnum_center_admins a
    where a.user_id = auth.uid()
  );
$alnum_admin$;

revoke all on function public.alnum_center_is_admin() from public, anon;
grant execute on function public.alnum_center_is_admin() to authenticated;

-- One shared profile per authenticated account.
create table if not exists public.alnum_center_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '' check (length(full_name) <= 120),
  whatsapp text not null default '' check (length(whatsapp) <= 24),
  province text not null default '' check (length(province) <= 100),
  city text not null default '' check (length(city) <= 100),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- A single account may request more than one role/unit.
-- Approval is performed only by a central ALNUM CENTER administrator.
create table if not exists public.alnum_center_role_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  unit text not null check (unit in ('center','kids','shop','digital','nutrition')),
  requested_role text not null check (
    requested_role in (
      'customer','guardian','tutor',
      'shop_partner','digital_partner','nutrition_partner'
    )
  ),
  applicant_note text not null default '' check (length(applicant_note) <= 3000),
  status text not null default 'pending'
    check (status in ('pending','approved','rejected','suspended')),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  review_note text not null default '' check (length(review_note) <= 2000),
  created_at timestamptz not null default now(),
  check (
    (requested_role = 'customer' and unit = 'center')
    or (requested_role in ('guardian','tutor') and unit = 'kids')
    or (requested_role = 'shop_partner' and unit = 'shop')
    or (requested_role = 'digital_partner' and unit = 'digital')
    or (requested_role = 'nutrition_partner' and unit = 'nutrition')
  ),
  check (
    (status = 'pending' and reviewed_by is null and reviewed_at is null)
    or (status <> 'pending' and reviewed_by is not null and reviewed_at is not null)
  )
);

create index if not exists alnum_center_role_requests_user_idx
  on public.alnum_center_role_requests(user_id, created_at desc);
create index if not exists alnum_center_role_requests_review_idx
  on public.alnum_center_role_requests(status, unit, created_at desc);

-- Effective access is granted here only after central admin approval.
-- No user-facing policy permits applicants to insert or modify their own roles.
create table if not exists public.alnum_center_user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  unit text not null check (unit in ('center','kids','shop','digital','nutrition')),
  role text not null check (
    role in (
      'customer','guardian','tutor',
      'shop_partner','digital_partner','nutrition_partner'
    )
  ),
  status text not null default 'active'
    check (status in ('active','suspended','revoked')),
  granted_from_request uuid references public.alnum_center_role_requests(id) on delete set null,
  granted_by uuid not null references auth.users(id),
  granted_at timestamptz not null default now(),
  unique (user_id, unit, role),
  check (
    (role = 'customer' and unit = 'center')
    or (role in ('guardian','tutor') and unit = 'kids')
    or (role = 'shop_partner' and unit = 'shop')
    or (role = 'digital_partner' and unit = 'digital')
    or (role = 'nutrition_partner' and unit = 'nutrition')
  )
);

create index if not exists alnum_center_user_roles_user_idx
  on public.alnum_center_user_roles(user_id, status);

-- Audit trail for central role decisions and access changes.
create table if not exists public.alnum_center_access_audit (
  id uuid primary key default gen_random_uuid(),
  target_user_id uuid references auth.users(id) on delete set null,
  role_request_id uuid references public.alnum_center_role_requests(id) on delete set null,
  user_role_id uuid references public.alnum_center_user_roles(id) on delete set null,
  action text not null,
  details jsonb not null default '{}'::jsonb
    check (jsonb_typeof(details) = 'object' and octet_length(details::text) <= 8000),
  actor_user_id uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create index if not exists alnum_center_access_audit_date_idx
  on public.alnum_center_access_audit(created_at desc);

alter table public.alnum_center_admins enable row level security;
alter table public.alnum_center_profiles enable row level security;
alter table public.alnum_center_role_requests enable row level security;
alter table public.alnum_center_user_roles enable row level security;
alter table public.alnum_center_access_audit enable row level security;

-- Admin roster: an administrator may see only their own row.
drop policy if exists "ALNUM central admins read own row" on public.alnum_center_admins;
create policy "ALNUM central admins read own row"
  on public.alnum_center_admins for select to authenticated
  using (user_id = auth.uid() and public.alnum_center_is_admin());

-- Profiles: each account reads/updates only its own profile; admins can inspect all.
drop policy if exists "ALNUM users read own profile" on public.alnum_center_profiles;
create policy "ALNUM users read own profile"
  on public.alnum_center_profiles for select to authenticated
  using (user_id = auth.uid() or public.alnum_center_is_admin());

drop policy if exists "ALNUM users create own profile" on public.alnum_center_profiles;
create policy "ALNUM users create own profile"
  on public.alnum_center_profiles for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists "ALNUM users update own profile" on public.alnum_center_profiles;
create policy "ALNUM users update own profile"
  on public.alnum_center_profiles for update to authenticated
  using (user_id = auth.uid() or public.alnum_center_is_admin())
  with check (user_id = auth.uid() or public.alnum_center_is_admin());

-- Role requests: applicants may submit pending requests and read their own status.
-- There is deliberately no applicant UPDATE or DELETE policy.
drop policy if exists "ALNUM users submit own role requests" on public.alnum_center_role_requests;
create policy "ALNUM users submit own role requests"
  on public.alnum_center_role_requests for insert to authenticated
  with check (
    user_id = auth.uid()
    and status = 'pending'
    and reviewed_by is null
    and reviewed_at is null
  );

drop policy if exists "ALNUM users read own role requests" on public.alnum_center_role_requests;
create policy "ALNUM users read own role requests"
  on public.alnum_center_role_requests for select to authenticated
  using (user_id = auth.uid() or public.alnum_center_is_admin());

drop policy if exists "ALNUM central admins review role requests" on public.alnum_center_role_requests;
create policy "ALNUM central admins review role requests"
  on public.alnum_center_role_requests for update to authenticated
  using (public.alnum_center_is_admin())
  with check (
    public.alnum_center_is_admin()
    and (
      (status = 'pending' and reviewed_by is null and reviewed_at is null)
      or (status <> 'pending' and reviewed_by = auth.uid() and reviewed_at is not null)
    )
  );

-- Role assignments: users can only read their own effective roles.
-- Only central administrators can create, change, suspend, or revoke roles.
drop policy if exists "ALNUM users read own roles" on public.alnum_center_user_roles;
create policy "ALNUM users read own roles"
  on public.alnum_center_user_roles for select to authenticated
  using (user_id = auth.uid() or public.alnum_center_is_admin());

drop policy if exists "ALNUM central admins manage roles" on public.alnum_center_user_roles;
create policy "ALNUM central admins manage roles"
  on public.alnum_center_user_roles for all to authenticated
  using (public.alnum_center_is_admin())
  with check (public.alnum_center_is_admin() and granted_by = auth.uid());

-- Audit is readable only by central administrators; append-only for clients.
drop policy if exists "ALNUM central admins read access audit" on public.alnum_center_access_audit;
create policy "ALNUM central admins read access audit"
  on public.alnum_center_access_audit for select to authenticated
  using (public.alnum_center_is_admin());

drop policy if exists "ALNUM central admins append access audit" on public.alnum_center_access_audit;
create policy "ALNUM central admins append access audit"
  on public.alnum_center_access_audit for insert to authenticated
  with check (public.alnum_center_is_admin() and actor_user_id = auth.uid());

-- Remove broad defaults, then grant only the operations covered by RLS above.
revoke all on public.alnum_center_admins from public, anon, authenticated;
revoke all on public.alnum_center_profiles from public, anon, authenticated;
revoke all on public.alnum_center_role_requests from public, anon, authenticated;
revoke all on public.alnum_center_user_roles from public, anon, authenticated;
revoke all on public.alnum_center_access_audit from public, anon, authenticated;

grant select on public.alnum_center_admins to authenticated;
grant select, insert, update on public.alnum_center_profiles to authenticated;
grant select, insert, update on public.alnum_center_role_requests to authenticated;
grant select, insert, update, delete on public.alnum_center_user_roles to authenticated;
grant select, insert on public.alnum_center_access_audit to authenticated;

-- BOOTSTRAP (manual, once, after review):
-- 1. Identify the manager's existing auth.users UUID in Supabase Authentication.
-- 2. Add only that UUID to public.alnum_center_admins:
--    insert into public.alnum_center_admins(user_id)
--    values ('GANTI_DENGAN_AUTH_USER_UUID_PENGELOLA')
--    on conflict do nothing;
-- 3. Do not copy a service_role key into index.html or any public page.
--
-- IMPORTANT IMPLEMENTATION NOTES:
-- - This file is a schema draft, not a live migration.
-- - Existing unit-specific admin tables are not removed or modified.
-- - Approval workflow must atomically update the request, grant the role,
--   and append the audit row on a trusted server-side path.
-- - A browser must never be allowed to self-assign tutor/partner/admin access.
-- - Customer signup, email/phone verification, guardian consent, and unit data
--   ownership still need integration and end-to-end tests before public launch.
