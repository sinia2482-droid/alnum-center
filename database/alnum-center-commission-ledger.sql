-- ALNUM CENTER · CENTRAL COMMISSION LEDGER
-- DRAFT ONLY: this file is NOT applied to Supabase.
-- Designed for four units: kids, shop, digital, nutrition.
-- Does not alter existing student, payment, order, or localStorage data.
-- Apply only after reviewing the live schema, backups, and role/account tests.
-- Never expose a Supabase service_role key in the browser.

create extension if not exists pgcrypto;

-- Only explicitly registered ALNUM administrators may read/manage this ledger.
create table if not exists public.alnum_commission_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create or replace function public.alnum_commission_is_admin()
returns boolean
language sql stable security definer
set search_path = ''
as $alnum_commission_admin$
  select exists (
    select 1 from public.alnum_commission_admins a
    where a.user_id = auth.uid()
  );
$alnum_commission_admin$;

revoke all on function public.alnum_commission_is_admin() from public, anon;
grant execute on function public.alnum_commission_is_admin() to authenticated;

-- One row per successfully paid source transaction.
-- source_id is text intentionally: each unit currently has a different source schema.
create table if not exists public.alnum_commission_transactions (
  id uuid primary key default gen_random_uuid(),
  unit text not null check (unit in ('kids','shop','digital','nutrition')),
  source_type text not null,
  source_id text not null,
  transaction_code text not null default '',
  beneficiary_type text not null default 'partner'
    check (beneficiary_type in ('partner','tutor','provider','other')),
  beneficiary_ref text not null default '',
  beneficiary_name text not null default '',
  currency text not null default 'IDR' check (currency = 'IDR'),
  gross_amount numeric(14,2) not null check (gross_amount > 0),
  commission_rate numeric(5,2) not null check (commission_rate >= 0 and commission_rate <= 100),
  alnum_amount numeric(14,2) not null check (alnum_amount >= 0),
  beneficiary_amount numeric(14,2) not null check (beneficiary_amount >= 0),
  transaction_status text not null default 'confirmed'
    check (transaction_status in ('confirmed','cancelled','refunded','reversed')),
  payout_status text not null default 'unpaid'
    check (payout_status in ('unpaid','partial','paid')),
  paid_at timestamptz not null default now(),
  reversed_at timestamptz,
  reversal_reason text not null default '',
  metadata jsonb not null default '{}'::jsonb
    check (jsonb_typeof(metadata) = 'object' and octet_length(metadata::text) <= 8000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (unit, source_type, source_id),
  check (round(alnum_amount + beneficiary_amount, 2) = round(gross_amount, 2)),
  check (round(alnum_amount, 2) = round(gross_amount * commission_rate / 100, 2))
);

create index if not exists alnum_commission_transactions_unit_date_idx
  on public.alnum_commission_transactions(unit, paid_at desc);
create index if not exists alnum_commission_transactions_status_idx
  on public.alnum_commission_transactions(transaction_status, payout_status);

-- A payout is a transfer to a tutor, store, or service provider.
create table if not exists public.alnum_commission_payouts (
  id uuid primary key default gen_random_uuid(),
  payout_code text not null unique,
  beneficiary_type text not null
    check (beneficiary_type in ('partner','tutor','provider','other')),
  beneficiary_ref text not null default '',
  beneficiary_name text not null,
  amount numeric(14,2) not null check (amount > 0),
  status text not null default 'draft'
    check (status in ('draft','approved','paid','cancelled')),
  payment_method text not null default '',
  payment_reference text not null default '',
  notes text not null default '',
  created_by uuid references auth.users(id),
  approved_by uuid references auth.users(id),
  paid_by uuid references auth.users(id),
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Link each payout to one or more transaction entitlements.
create table if not exists public.alnum_commission_payout_items (
  id uuid primary key default gen_random_uuid(),
  payout_id uuid not null references public.alnum_commission_payouts(id) on delete cascade,
  commission_transaction_id uuid not null references public.alnum_commission_transactions(id) on delete restrict,
  amount numeric(14,2) not null check (amount > 0),
  created_at timestamptz not null default now(),
  unique (payout_id, commission_transaction_id)
);

create index if not exists alnum_commission_payout_items_tx_idx
  on public.alnum_commission_payout_items(commission_transaction_id);

-- Append-only operational history for review and reconciliation.
create table if not exists public.alnum_commission_audit (
  id uuid primary key default gen_random_uuid(),
  commission_transaction_id uuid references public.alnum_commission_transactions(id) on delete set null,
  payout_id uuid references public.alnum_commission_payouts(id) on delete set null,
  action text not null,
  details jsonb not null default '{}'::jsonb
    check (jsonb_typeof(details) = 'object' and octet_length(details::text) <= 8000),
  actor_user_id uuid references auth.users(id),
  created_at timestamptz not null default now()
);

-- RLS: no public/anonymous access. Browser clients do not get direct write access.
alter table public.alnum_commission_admins enable row level security;
alter table public.alnum_commission_transactions enable row level security;
alter table public.alnum_commission_payouts enable row level security;
alter table public.alnum_commission_payout_items enable row level security;
alter table public.alnum_commission_audit enable row level security;

drop policy if exists "ALNUM commission admins read own admin row" on public.alnum_commission_admins;
create policy "ALNUM commission admins read own admin row"
  on public.alnum_commission_admins for select to authenticated
  using (user_id = auth.uid() and public.alnum_commission_is_admin());

drop policy if exists "ALNUM admins manage commission transactions" on public.alnum_commission_transactions;
create policy "ALNUM admins manage commission transactions"
  on public.alnum_commission_transactions for all to authenticated
  using (public.alnum_commission_is_admin())
  with check (public.alnum_commission_is_admin());

drop policy if exists "ALNUM admins manage commission payouts" on public.alnum_commission_payouts;
create policy "ALNUM admins manage commission payouts"
  on public.alnum_commission_payouts for all to authenticated
  using (public.alnum_commission_is_admin())
  with check (public.alnum_commission_is_admin());

drop policy if exists "ALNUM admins manage commission payout items" on public.alnum_commission_payout_items;
create policy "ALNUM admins manage commission payout items"
  on public.alnum_commission_payout_items for all to authenticated
  using (public.alnum_commission_is_admin())
  with check (public.alnum_commission_is_admin());

drop policy if exists "ALNUM admins read commission audit" on public.alnum_commission_audit;
create policy "ALNUM admins read commission audit"
  on public.alnum_commission_audit for select to authenticated
  using (public.alnum_commission_is_admin());

drop policy if exists "ALNUM admins append commission audit" on public.alnum_commission_audit;
create policy "ALNUM admins append commission audit"
  on public.alnum_commission_audit for insert to authenticated
  with check (public.alnum_commission_is_admin());

revoke all on public.alnum_commission_admins from public, anon, authenticated;
revoke all on public.alnum_commission_transactions from public, anon, authenticated;
revoke all on public.alnum_commission_payouts from public, anon, authenticated;
revoke all on public.alnum_commission_payout_items from public, anon, authenticated;
revoke all on public.alnum_commission_audit from public, anon, authenticated;

grant select on public.alnum_commission_admins to authenticated;
grant select, insert, update, delete on public.alnum_commission_transactions to authenticated;
grant select, insert, update, delete on public.alnum_commission_payouts to authenticated;
grant select, insert, update, delete on public.alnum_commission_payout_items to authenticated;
grant select, insert on public.alnum_commission_audit to authenticated;

-- Trusted server-side integration only: call after a payment is verified as successful.
-- Idempotency is enforced by (unit, source_type, source_id); duplicate events do not duplicate income.
create or replace function public.alnum_record_commission(
  p_unit text,
  p_source_type text,
  p_source_id text,
  p_beneficiary_type text,
  p_beneficiary_ref text,
  p_beneficiary_name text,
  p_gross_amount numeric,
  p_commission_rate numeric,
  p_transaction_code text default ''
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $alnum_record_commission$
declare
  v_id uuid;
  v_alnum numeric(14,2);
begin
  if auth.uid() is null or not public.alnum_commission_is_admin() then
    raise exception 'Not authorized';
  end if;
  if p_unit not in ('kids','shop','digital','nutrition') then
    raise exception 'Invalid ALNUM unit';
  end if;
  if p_source_type is null or length(trim(p_source_type)) = 0
     or p_source_id is null or length(trim(p_source_id)) = 0 then
    raise exception 'Source type and source id are required';
  end if;
  if p_gross_amount is null or p_gross_amount <= 0
     or p_commission_rate is null or p_commission_rate < 0 or p_commission_rate > 100 then
    raise exception 'Invalid gross amount or commission rate';
  end if;

  v_alnum := round(p_gross_amount * p_commission_rate / 100, 2);

  insert into public.alnum_commission_transactions (
    unit, source_type, source_id, transaction_code,
    beneficiary_type, beneficiary_ref, beneficiary_name,
    gross_amount, commission_rate, alnum_amount, beneficiary_amount
  ) values (
    p_unit, p_source_type, p_source_id, coalesce(p_transaction_code, ''),
    coalesce(p_beneficiary_type, 'partner'), coalesce(p_beneficiary_ref, ''),
    coalesce(p_beneficiary_name, ''), p_gross_amount, p_commission_rate,
    v_alnum, round(p_gross_amount - v_alnum, 2)
  )
  on conflict (unit, source_type, source_id) do nothing
  returning id into v_id;

  if v_id is not null then
    insert into public.alnum_commission_audit (
      commission_transaction_id, action, details, actor_user_id
    ) values (
      v_id, 'commission_recorded',
      jsonb_build_object('unit', p_unit, 'gross_amount', p_gross_amount,
                         'commission_rate', p_commission_rate, 'alnum_amount', v_alnum),
      auth.uid()
    );
  end if;
  return v_id;
end;
$alnum_record_commission$;

revoke all on function public.alnum_record_commission(text,text,text,text,text,text,numeric,numeric,text) from public, anon;
grant execute on function public.alnum_record_commission(text,text,text,text,text,text,numeric,numeric,text) to authenticated;

-- Bootstrap: after review, insert the manager's Supabase Auth UUID:
-- insert into public.alnum_commission_admins(user_id)
-- values ('GANTI_DENGAN_AUTH_USER_UUID_PENGELOLA')
-- on conflict do nothing;

-- IMPORTANT IMPLEMENTATION NOTES:
-- 1) This ledger is a draft and is not connected to live payment/order events yet.
-- 2) Do not count pending, failed, cancelled, or refunded payments as ALNUM income.
-- 3) For Kids, beneficiary_amount is the tutor/provider share; for Shop/Nutrition it is the partner share.
-- 4) Digital provider/partner share is recorded separately from ALNUM's commission.
-- 5) Set each transaction's commission_rate from the approved agreement at sale time.
--    Shop/Nutrition may start at 20%; Kids/Digital remain agreement-based until rates are approved.
-- 6) Payout status must only become paid after actual transfer verification.
-- 7) Review payout allocation totals and refund/reversal handling before production use.
