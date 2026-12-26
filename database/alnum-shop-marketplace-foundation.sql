-- ALNUM SHOP marketplace foundation
-- Run this script in Supabase SQL Editor only after reviewing it.
-- This creates separate merchant marketplace tables; it does NOT modify
-- alnum_center_data, alnum_public_orders, or the legacy ALNUM-owned catalog.

create extension if not exists pgcrypto;

create table if not exists public.alnum_shop_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create or replace function public.alnum_shop_is_admin()
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select exists (
    select 1 from public.alnum_shop_admins a
    where a.user_id = auth.uid()
  );
$$;

revoke all on function public.alnum_shop_is_admin() from public;
grant execute on function public.alnum_shop_is_admin() to authenticated;

create table if not exists public.alnum_shop_stores (
  id uuid primary key default gen_random_uuid(),
  owner_user_id uuid not null references auth.users(id) on delete restrict,
  store_name text not null check (length(trim(store_name)) between 2 and 100),
  description text not null default '',
  whatsapp text not null default '',
  city text not null default '',
  province text not null default '',
  status text not null default 'pending'
    check (status in ('pending','approved','rejected','suspended')),
  commission_rate numeric(5,2) not null default 20
    check (commission_rate >= 0 and commission_rate <= 100),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.alnum_shop_stores alter column commission_rate set default 20;

create table if not exists public.alnum_shop_products (
  id uuid primary key default gen_random_uuid(),
  store_id uuid not null references public.alnum_shop_stores(id) on delete cascade,
  name text not null check (length(trim(name)) between 2 and 160),
  description text not null default '',
  category text not null default 'Lainnya',
  price numeric(14,2) not null check (price >= 0),
  stock integer not null default 0 check (stock >= 0),
  image_url text not null default '',
  status text not null default 'pending'
    check (status in ('pending','approved','rejected','suspended')),
  is_active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.alnum_shop_orders (
  id uuid primary key default gen_random_uuid(),
  order_code text not null unique,
  store_id uuid not null references public.alnum_shop_stores(id) on delete restrict,
  buyer_user_id uuid not null references auth.users(id) on delete restrict,
  subtotal numeric(14,2) not null check (subtotal >= 0),
  shipping_cost numeric(14,2) not null default 0 check (shipping_cost >= 0),
  total numeric(14,2) not null check (total >= 0),
  payment_status text not null default 'awaiting_payment'
    check (payment_status in ('awaiting_payment','paid','failed','refunded')),
  order_status text not null default 'new'
    check (order_status in ('new','processing','shipped','delivered','cancelled')),
  shipping_address jsonb not null default '{}'::jsonb,
  courier text not null default '',
  tracking_number text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.alnum_shop_order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.alnum_shop_orders(id) on delete cascade,
  product_id uuid references public.alnum_shop_products(id) on delete set null,
  product_name text not null,
  unit_price numeric(14,2) not null check (unit_price >= 0),
  quantity integer not null check (quantity > 0),
  line_total numeric(14,2) not null check (line_total >= 0)
);

create table if not exists public.alnum_shop_commissions (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.alnum_shop_orders(id) on delete restrict,
  store_id uuid not null references public.alnum_shop_stores(id) on delete restrict,
  commission_rate numeric(5,2) not null check (commission_rate >= 0 and commission_rate <= 100),
  sale_basis numeric(14,2) not null check (sale_basis >= 0),
  commission_amount numeric(14,2) not null check (commission_amount >= 0),
  status text not null default 'pending'
    check (status in ('pending','confirmed','paid','reversed')),
  created_at timestamptz not null default now(),
  unique (order_id)
);

create table if not exists public.alnum_shop_conversations (
  id uuid primary key default gen_random_uuid(),
  store_id uuid not null references public.alnum_shop_stores(id) on delete cascade,
  customer_user_id uuid not null references auth.users(id) on delete cascade,
  merchant_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (store_id, customer_user_id)
);

create table if not exists public.alnum_shop_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.alnum_shop_conversations(id) on delete cascade,
  sender_user_id uuid not null references auth.users(id) on delete restrict,
  message text not null check (length(trim(message)) between 1 and 5000),
  created_at timestamptz not null default now()
);

-- Katalog produk milik ALNUM CENTER (terpisah dari produk toko mitra).
-- owner_id adalah akun pengelola yang menerbitkan produk ke etalase publik.
create table if not exists public.alnum_shop_catalog (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete restrict,
  product_id text not null,
  name text not null check (length(trim(name)) between 2 and 160),
  category text not null default 'Umum',
  price numeric(14,2) not null default 0 check (price >= 0),
  stock integer not null default 0 check (stock >= 0),
  active boolean not null default false,
  updated_at timestamptz not null default now(),
  unique (owner_id, product_id)
);

create index if not exists alnum_shop_stores_owner_idx
  on public.alnum_shop_stores(owner_user_id);
create index if not exists alnum_shop_products_store_idx
  on public.alnum_shop_products(store_id);
create index if not exists alnum_shop_products_public_idx
  on public.alnum_shop_products(status, is_active);
create index if not exists alnum_shop_orders_store_idx
  on public.alnum_shop_orders(store_id, created_at desc);
create index if not exists alnum_shop_orders_buyer_idx
  on public.alnum_shop_orders(buyer_user_id, created_at desc);
create index if not exists alnum_shop_messages_conversation_idx
  on public.alnum_shop_messages(conversation_id, created_at);

alter table public.alnum_shop_admins enable row level security;
alter table public.alnum_shop_catalog enable row level security;
alter table public.alnum_shop_stores enable row level security;
alter table public.alnum_shop_products enable row level security;
alter table public.alnum_shop_orders enable row level security;
alter table public.alnum_shop_order_items enable row level security;
alter table public.alnum_shop_commissions enable row level security;
alter table public.alnum_shop_conversations enable row level security;
alter table public.alnum_shop_messages enable row level security;

drop policy if exists "ALNUM admins read admin list" on public.alnum_shop_admins;
create policy "ALNUM admins read admin list"
  on public.alnum_shop_admins for select to authenticated
  using (public.alnum_shop_is_admin());

drop policy if exists "Public reads active ALNUM catalog" on public.alnum_shop_catalog;
create policy "Public reads active ALNUM catalog"
  on public.alnum_shop_catalog for select to anon, authenticated
  using (active = true and stock > 0);

drop policy if exists "ALNUM account manages own catalog rows" on public.alnum_shop_catalog;
create policy "ALNUM account manages own catalog rows"
  on public.alnum_shop_catalog for all to authenticated
  using (owner_id = auth.uid())
  with check (owner_id = auth.uid());

drop policy if exists "ALNUM admins manage catalog" on public.alnum_shop_catalog;
create policy "ALNUM admins manage catalog"
  on public.alnum_shop_catalog for all to authenticated
  using (public.alnum_shop_is_admin())
  with check (public.alnum_shop_is_admin());

drop policy if exists "Public approved stores and store owners/admins read stores" on public.alnum_shop_stores;
create policy "Public approved stores and store owners/admins read stores"
  on public.alnum_shop_stores for select to anon, authenticated
  using (status = 'approved' or owner_user_id = auth.uid() or public.alnum_shop_is_admin());

drop policy if exists "Signed-in users apply for a store" on public.alnum_shop_stores;
create policy "Signed-in users apply for a store"
  on public.alnum_shop_stores for insert to authenticated
  with check (owner_user_id = auth.uid() and status = 'pending');

drop policy if exists "Admins manage stores" on public.alnum_shop_stores;
create policy "Admins manage stores"
  on public.alnum_shop_stores for all to authenticated
  using (public.alnum_shop_is_admin())
  with check (public.alnum_shop_is_admin());

drop policy if exists "Public sees approved active products in approved stores" on public.alnum_shop_products;
create policy "Public sees approved active products in approved stores"
  on public.alnum_shop_products for select to anon, authenticated
  using (
    status = 'approved' and is_active = true
    and exists (
      select 1 from public.alnum_shop_stores s
      where s.id = store_id and s.status = 'approved'
    )
  );

drop policy if exists "Store owners read their products" on public.alnum_shop_products;
create policy "Store owners read their products"
  on public.alnum_shop_products for select to authenticated
  using (
    exists (select 1 from public.alnum_shop_stores s
      where s.id = store_id and s.owner_user_id = auth.uid())
    or public.alnum_shop_is_admin()
  );

drop policy if exists "Store owners submit products for review" on public.alnum_shop_products;
create policy "Store owners submit products for review"
  on public.alnum_shop_products for insert to authenticated
  with check (
    status = 'pending' and is_active = false
    and exists (select 1 from public.alnum_shop_stores s
      where s.id = store_id and s.owner_user_id = auth.uid() and s.status = 'approved')
  );

drop policy if exists "Store owners edit pending products only" on public.alnum_shop_products;
create policy "Store owners edit pending products only"
  on public.alnum_shop_products for update to authenticated
  using (
    status = 'pending'
    and exists (select 1 from public.alnum_shop_stores s
      where s.id = store_id and s.owner_user_id = auth.uid())
  )
  with check (
    status = 'pending' and is_active = false
    and exists (select 1 from public.alnum_shop_stores s
      where s.id = store_id and s.owner_user_id = auth.uid())
  );

drop policy if exists "Admins manage products" on public.alnum_shop_products;
create policy "Admins manage products"
  on public.alnum_shop_products for all to authenticated
  using (public.alnum_shop_is_admin())
  with check (public.alnum_shop_is_admin());

drop policy if exists "Buyers sellers and admins read orders" on public.alnum_shop_orders;
create policy "Buyers sellers and admins read orders"
  on public.alnum_shop_orders for select to authenticated
  using (
    buyer_user_id = auth.uid()
    or exists (select 1 from public.alnum_shop_stores s
      where s.id = store_id and s.owner_user_id = auth.uid())
    or public.alnum_shop_is_admin()
  );

drop policy if exists "Order participants and admins read order items" on public.alnum_shop_order_items;
create policy "Order participants and admins read order items"
  on public.alnum_shop_order_items for select to authenticated
  using (
    exists (select 1 from public.alnum_shop_orders o
      where o.id = order_id and (
        o.buyer_user_id = auth.uid()
        or exists (select 1 from public.alnum_shop_stores s
          where s.id = o.store_id and s.owner_user_id = auth.uid())
        or public.alnum_shop_is_admin()
      ))
  );

drop policy if exists "Store owners and admins read commissions" on public.alnum_shop_commissions;
create policy "Store owners and admins read commissions"
  on public.alnum_shop_commissions for select to authenticated
  using (
    exists (select 1 from public.alnum_shop_stores s
      where s.id = store_id and s.owner_user_id = auth.uid())
    or public.alnum_shop_is_admin()
  );

drop policy if exists "Conversation participants and admins read conversations" on public.alnum_shop_conversations;
create policy "Conversation participants and admins read conversations"
  on public.alnum_shop_conversations for select to authenticated
  using (
    customer_user_id = auth.uid()
    or merchant_user_id = auth.uid()
    or public.alnum_shop_is_admin()
  );

drop policy if exists "Customers start conversations with approved stores" on public.alnum_shop_conversations;
create policy "Customers start conversations with approved stores"
  on public.alnum_shop_conversations for insert to authenticated
  with check (
    customer_user_id = auth.uid()
    and exists (select 1 from public.alnum_shop_stores s
      where s.id = store_id and s.owner_user_id = merchant_user_id and s.status = 'approved')
  );

drop policy if exists "Conversation participants and admins read messages" on public.alnum_shop_messages;
create policy "Conversation participants and admins read messages"
  on public.alnum_shop_messages for select to authenticated
  using (
    exists (select 1 from public.alnum_shop_conversations c
      where c.id = conversation_id and (
        c.customer_user_id = auth.uid()
        or c.merchant_user_id = auth.uid()
        or public.alnum_shop_is_admin()
      ))
  );

drop policy if exists "Participants send messages as themselves" on public.alnum_shop_messages;
create policy "Participants send messages as themselves"
  on public.alnum_shop_messages for insert to authenticated
  with check (
    sender_user_id = auth.uid()
    and exists (select 1 from public.alnum_shop_conversations c
      where c.id = conversation_id
        and (c.customer_user_id = auth.uid() or c.merchant_user_id = auth.uid()))
  );

-- Public catalog read privileges.
-- RLS policies above still restrict anonymous reads to approved stores/products only.
-- No public write privileges are granted for stores, products, orders, or commissions.
grant select on public.alnum_shop_stores to anon, authenticated;
grant select on public.alnum_shop_products to anon, authenticated;

-- IMPORTANT SECURITY / NEXT IMPLEMENTATION STEPS:
-- 1. Add the ALNUM manager's real Supabase Auth UUID to alnum_shop_admins.
--    Example (replace the placeholder, then run separately):
--    insert into public.alnum_shop_admins(user_id)
--    values ('PASTE_REAL_MANAGER_AUTH_UUID_HERE')
--    on conflict do nothing;
-- 2. Do not allow browser clients to insert/update orders, order items, or commissions.
--    Implement checkout, payment confirmation, stock deduction, and commission creation
--    in trusted server-side Edge Functions/RPCs after selecting a payment provider.
-- 3. Keep Supabase service-role keys out of all browser/PWA files.
-- 4. This script is a database foundation only; it does not activate marketplace UI
--    or change the existing ALNUM CENTER app until it is run and the app is integrated.
