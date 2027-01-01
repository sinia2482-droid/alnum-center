-- ALNUM CENTER · TABEL PENDAFTARAN MITRA
-- Jalankan di Supabase SQL Editor.
-- Sebelum menjalankan: ganti SEMUA PASTE_AUTH_USER_UUID_HERE dengan UUID akun Pengelola ALNUM CENTER.
-- UUID dapat disalin dari aplikasi ALNUM CENTER > Pengaturan setelah Pengelola login.
-- Script ini tidak menghapus data aplikasi maupun data pendaftaran yang sudah ada.

create table if not exists public.alnum_partner_applications (
 id uuid primary key default gen_random_uuid(),
 unit text not null check (unit in ('kids','shop','digital','nutrition')),
 business_name text not null,
 owner_name text not null,
 whatsapp text not null,
 region text not null,
 category text not null default '',
 details jsonb not null default '{}'::jsonb,
 status text not null default 'pending' check (status in ('pending','approved','rejected')),
 created_at timestamptz not null default now(),
 reviewed_at timestamptz,
 reviewed_by uuid references auth.users(id)
);

create index if not exists alnum_partner_applications_pending_idx
 on public.alnum_partner_applications(status, created_at desc);

alter table public.alnum_partner_applications enable row level security;

drop policy if exists "ALNUM public can submit partner applications" on public.alnum_partner_applications;
drop policy if exists "ALNUM manager can read partner applications" on public.alnum_partner_applications;
drop policy if exists "ALNUM manager can review partner applications" on public.alnum_partner_applications;

create policy "ALNUM public can submit partner applications"
 on public.alnum_partner_applications for insert to anon, authenticated
 with check (status = 'pending' and reviewed_at is null and reviewed_by is null);

create policy "ALNUM manager can read partner applications"
 on public.alnum_partner_applications for select to authenticated
 using (auth.uid() = 'PASTE_AUTH_USER_UUID_HERE'::uuid);

create policy "ALNUM manager can review partner applications"
 on public.alnum_partner_applications for update to authenticated
 using (auth.uid() = 'PASTE_AUTH_USER_UUID_HERE'::uuid)
 with check (auth.uid() = 'PASTE_AUTH_USER_UUID_HERE'::uuid);

grant insert on public.alnum_partner_applications to anon, authenticated;
grant select, update on public.alnum_partner_applications to authenticated;
