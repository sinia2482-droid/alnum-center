-- ALNUM CENTER · CENTRAL FINANCE READ MODELS
-- DRAFT ONLY: apply after alnum-center-commission-ledger.sql.
-- These views do not modify existing records or create income entries.
-- They show only confirmed ledger transactions; reversals/refunds/cancellations are excluded.
-- PostgreSQL 15+ supports security_invoker views so underlying RLS remains effective.

create or replace view public.alnum_finance_unit_summary
with (security_invoker = true)
as
select
  unit,
  count(*)::bigint as confirmed_transactions,
  coalesce(sum(gross_amount), 0)::numeric(14,2) as gross_confirmed_amount,
  coalesce(sum(alnum_amount), 0)::numeric(14,2) as alnum_confirmed_income,
  coalesce(sum(beneficiary_amount), 0)::numeric(14,2) as beneficiary_entitlement,
  coalesce(sum(case when payout_status = 'paid' then beneficiary_amount else 0 end), 0)::numeric(14,2) as beneficiary_paid_amount,
  coalesce(sum(case when payout_status <> 'paid' then beneficiary_amount else 0 end), 0)::numeric(14,2) as beneficiary_entitlement_not_marked_paid
from public.alnum_commission_transactions
where transaction_status = 'confirmed'
group by unit;

create or replace view public.alnum_finance_monthly_summary
with (security_invoker = true)
as
select
  date_trunc('month', paid_at)::date as month,
  unit,
  count(*)::bigint as confirmed_transactions,
  coalesce(sum(gross_amount), 0)::numeric(14,2) as gross_confirmed_amount,
  coalesce(sum(alnum_amount), 0)::numeric(14,2) as alnum_confirmed_income,
  coalesce(sum(beneficiary_amount), 0)::numeric(14,2) as beneficiary_entitlement
from public.alnum_commission_transactions
where transaction_status = 'confirmed'
group by date_trunc('month', paid_at)::date, unit;

revoke all on public.alnum_finance_unit_summary from public, anon;
revoke all on public.alnum_finance_monthly_summary from public, anon;
grant select on public.alnum_finance_unit_summary to authenticated;
grant select on public.alnum_finance_monthly_summary to authenticated;

comment on view public.alnum_finance_unit_summary is
  'Admin-only read model; totals are derived from confirmed central commission ledger rows.';
comment on view public.alnum_finance_monthly_summary is
  'Admin-only monthly read model; excludes cancelled, refunded, and reversed rows.';
