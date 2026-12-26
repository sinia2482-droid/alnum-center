-- ALNUM CENTER · Penerimaan pendaftaran mitra publik
-- Jalankan setelah fondasi ALNUM SHOP (alnum_shop_admins + alnum_shop_is_admin) tersedia.
-- Tabel terpisah: tidak mengubah data siswa, pembayaran, pesanan, atau katalog lama.

-- Daftar pengelola berizin untuk membaca dan memeriksa pengajuan.
create table if not exists public.alnum_shop_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
revoke all on public.alnum_shop_admins from public, anon, authenticated;

create or replace function public.alnum_shop_is_admin()
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $function$
  select exists (
    select 1 from public.alnum_shop_admins a
    where a.user_id = auth.uid()
  );
$function$;
revoke all on function public.alnum_shop_is_admin() from public, anon;
grant execute on function public.alnum_shop_is_admin() to authenticated;

create table if not exists public.alnum_partner_applications (
  id uuid primary key default gen_random_uuid(),
  unit text not null check (unit in ('shop','digital','nutrition')),
  business_name text not null check (length(trim(business_name)) between 2 and 100),
  owner_name text not null check (length(trim(owner_name)) between 2 and 100),
  whatsapp text not null check (length(trim(whatsapp)) between 8 and 24),
  region text not null default '' check (length(region) <= 100),
  category text not null default '' check (length(category) <= 100),
  details jsonb not null default '{}'::jsonb
    check (jsonb_typeof(details) = 'object' and octet_length(details::text) <= 5000),
  status text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);

create index if not exists alnum_partner_applications_pending_idx
  on public.alnum_partner_applications(status, created_at desc);

alter table public.alnum_partner_applications enable row level security;

drop policy if exists "Public submits pending ALNUM partner applications" on public.alnum_partner_applications;
create policy "Public submits pending ALNUM partner applications"
  on public.alnum_partner_applications for insert to anon, authenticated
  with check (
    status = 'pending'
    and reviewed_at is null
    and reviewed_by is null
    and unit in ('shop','digital','nutrition')
    and length(trim(business_name)) between 2 and 100
    and length(trim(owner_name)) between 2 and 100
    and length(trim(whatsapp)) between 8 and 24
  );

drop policy if exists "ALNUM admins read partner applications" on public.alnum_partner_applications;
create policy "ALNUM admins read partner applications"
  on public.alnum_partner_applications for select to authenticated
  using (public.alnum_shop_is_admin());

drop policy if exists "ALNUM admins review partner applications" on public.alnum_partner_applications;
create policy "ALNUM admins review partner applications"
  on public.alnum_partner_applications for update to authenticated
  using (public.alnum_shop_is_admin())
  with check (
    public.alnum_shop_is_admin()
    and status in ('pending','approved','rejected')
  );

revoke all on public.alnum_partner_applications from public;
grant insert on public.alnum_partner_applications to anon, authenticated;
grant select, update on public.alnum_partner_applications to authenticated;

-- PENTING: masukkan UUID akun login pengelola ALNUM CENTER satu kali ke daftar admin.
-- Ambil UUID dari Supabase > Authentication > Users, lalu jalankan:
-- insert into public.alnum_shop_admins(user_id)
-- values ('GANTI_DENGAN_AUTH_USER_UUID_PENGELOLA')
-- on conflict do nothing;
--
-- Tidak ada akses publik untuk membaca atau mengubah pendaftaran.
-- Kunci service_role tidak digunakan di browser.
