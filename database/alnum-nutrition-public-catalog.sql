-- ALNUM NUTRITION · katalog publik produk mitra
-- DRAFT ONLY: tinjau dan jalankan di Supabase SQL Editor setelah memastikan
-- database/alnum-partner-applications.sql sudah diterapkan dan admin terdaftar.
-- Tidak mengubah tabel siswa, pesanan lama, stok, atau keuangan ALNUM CENTER.

create table if not exists public.alnum_nutrition_public_products (
  id uuid primary key default gen_random_uuid(),
  partner_application_id uuid not null
    references public.alnum_partner_applications(id) on delete restrict,
  source_product_id text not null,
  partner_name text not null default '',
  partner_whatsapp text not null default '',
  partner_region text not null default '',
  name text not null check (length(trim(name)) between 2 and 160),
  category text not null default 'Lainnya',
  registration text not null default '',
  registration_proof text not null default '',
  price numeric(14,2) not null default 0 check (price >= 0),
  description text not null default '',
  image_url text not null default '',
  status text not null default 'pending'
    check (status in ('pending','approved','rejected','suspended')),
  updated_at timestamptz not null default now(),
  unique (partner_application_id, source_product_id)
);

create index if not exists alnum_nutrition_public_products_status_idx
  on public.alnum_nutrition_public_products(status, updated_at desc);

alter table public.alnum_nutrition_public_products enable row level security;

drop policy if exists "Public reads approved nutrition products" on public.alnum_nutrition_public_products;
create policy "Public reads approved nutrition products"
  on public.alnum_nutrition_public_products for select to anon, authenticated
  using (
    status = 'approved'
    and exists (
      select 1 from public.alnum_partner_applications a
      where a.id = partner_application_id
        and a.unit = 'nutrition'
        and a.status = 'approved'
    )
  );

drop policy if exists "ALNUM admins manage nutrition public products" on public.alnum_nutrition_public_products;
create policy "ALNUM admins manage nutrition public products"
  on public.alnum_nutrition_public_products for all to authenticated
  using (public.alnum_shop_is_admin())
  with check (public.alnum_shop_is_admin());

grant select on public.alnum_nutrition_public_products to anon, authenticated;
grant select, insert, update, delete on public.alnum_nutrition_public_products to authenticated;
