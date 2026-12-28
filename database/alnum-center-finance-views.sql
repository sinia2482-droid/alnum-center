-- ALNUM CENTER · CENTRAL FINANCE READ MODELS
-- DRAFT ONLY: apply after alnum-center-commission-ledger.sql.
-- These views do not modify existing records or create income entries.
-- Only confirmed ledger transactions are included.
-- PostgreSQL 15+ supports security_invoker views so underlying RLS remains effective.
--
-- Payout amounts are calculated from payout_items linked to payouts whose status
-- is actually 'paid'. This correctly handles partial payouts and avoids relying
-- only on the transaction-level payout_status label.

create or replace view public.alnum_finance_unit_summary
with (security_invoker = true)
as
with paid_allocations as (
  select
    pi.commission_transaction_id,
    sum(pi.amount)::numeric(14,2) as paid_amount
  from public.alnum_commission_payout_items pi
  join public.alnum_commission_payouts p on p.id = pi.payout_id
  where p.status = 'paid'
  group by pi.commission_transaction_id
),
confirmed as (
  select
    t.*,
    coalesce(pa.paid_amount, 0)::numeric(14,2) as actual_paid_amount
  from public.alnum_commission_transactions t
  left join paid_allocations pa on pa.commission_transaction_id = t.id
  where t.transaction_status = 'confirmed'
)
select
  unit,
  count(*)::bigint as confirmed_transactions,
  coalesce(sum(gross_amount), 0)::numeric(14,2) as gross_confirmed_amount,
  coalesce(sum(alnum_amount), 0)::numeric(14,2) as alnum_confirmed_income,
  coalesce(sum(beneficiary_amount), 0)::numeric(14,2) as beneficiary_entitlement,
  coalesce(sum(actual_paid_amount), 0)::numeric(14,2) as beneficiary_paid_amount,
  coalesce(sum(greatest(beneficiary_amount - actual_paid_amount, 0)), 0)::numeric(14,2) as beneficiary_entitlement_not_marked_paid
from confirmed
group by unit;

create or replace view public.alnum_finance_monthly_summary
with (security_invoker = true)
as
with paid_allocations as (
  select
    pi.commission_transaction_id,
    sum(pi.amount)::numeric(14,2) as paid_amount
  from public.alnum_commission_payout_items pi
  join public.alnum_commission_payouts p on p.id = pi.payout_id
  where p.status = 'paid'
  group by pi.commission_transaction_id
),
confirmed as (
  select
    t.*,
    coalesce(pa.paid_amount, 0)::numeric(14,2) as actual_paid_amount
  from public.alnum_commission_transactions t
  left join paid_allocations pa on pa.commission_transaction_id = t.id
  where t.transaction_status = 'confirmed'
)
select
  date_trunc('month', paid_at)::date as month,
  unit,
  count(*)::bigint as confirmed_transactions,
  coalesce(sum(gross_amount), 0)::numeric(14,2) as gross_confirmed_amount,
  coalesce(sum(alnum_amount), 0)::numeric(14,2) as alnum_confirmed_income,
  coalesce(sum(beneficiary_amount), 0)::numeric(14,2) as beneficiary_entitlement,
  coalesce(sum(actual_paid_amount), 0)::numeric(14,2) as beneficiary_paid_amount,
  coalesce(sum(greatest(beneficiary_amount - actual_paid_amount, 0)), 0)::numeric(14,2) as beneficiary_entitlement_not_marked_paid
from confirmed
group by date_trunc('month', paid_at)::date, unit;

revoke all on public.alnum_finance_unit_summary from public, anon;
revoke all on public.alnum_finance_monthly_summary from public, anon;
grant select on public.alnum_finance_unit_summary to authenticated;
grant select on public.alnum_finance_monthly_summary to authenticated;

comment on view public.alnum_finance_unit_summary is
  'Admin-only read model; confirmed commission totals and actual paid beneficiary allocations.';
comment on view public.alnum_finance_monthly_summary is
  'Admin-only monthly read model; confirmed totals and actual paid beneficiary allocations.';
