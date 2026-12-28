-- ALNUM CENTER · PAYOUT PREFLIGHT DIAGNOSTICS
-- READ ONLY. Run BEFORE applying alnum-center-payout-guardrails.sql.
-- Review every returned row. Do not auto-correct or delete historical records.
-- Requires alnum-center-commission-ledger.sql.

-- 1) Allocation total above the beneficiary's confirmed entitlement.
select
  t.id as commission_transaction_id,
  t.unit,
  t.source_type,
  t.source_id,
  t.beneficiary_type,
  t.beneficiary_ref,
  t.transaction_status,
  t.beneficiary_amount,
  coalesce(sum(case when p.status <> 'cancelled' then pi.amount else 0 end),0)::numeric(14,2)
    as active_allocated_amount
from public.alnum_commission_transactions t
left join public.alnum_commission_payout_items pi
  on pi.commission_transaction_id = t.id
left join public.alnum_commission_payouts p on p.id = pi.payout_id
group by t.id
having coalesce(sum(case when p.status <> 'cancelled' then pi.amount else 0 end),0)
       > t.beneficiary_amount
order by t.unit, t.paid_at;

-- 2) Payout item beneficiary differs from payout beneficiary.
select
  p.id as payout_id,
  p.payout_code,
  p.status,
  p.beneficiary_type as payout_beneficiary_type,
  p.beneficiary_ref as payout_beneficiary_ref,
  t.id as commission_transaction_id,
  t.beneficiary_type as transaction_beneficiary_type,
  t.beneficiary_ref as transaction_beneficiary_ref
from public.alnum_commission_payout_items pi
join public.alnum_commission_payouts p on p.id = pi.payout_id
join public.alnum_commission_transactions t on t.id = pi.commission_transaction_id
where p.beneficiary_type <> t.beneficiary_type
   or p.beneficiary_ref <> t.beneficiary_ref;

-- 3) Paid payouts whose allocated total does not equal payout amount.
select
  p.id as payout_id,
  p.payout_code,
  p.amount as payout_amount,
  coalesce(sum(pi.amount),0)::numeric(14,2) as allocated_amount,
  p.payment_reference,
  p.paid_at
from public.alnum_commission_payouts p
left join public.alnum_commission_payout_items pi on pi.payout_id = p.id
where p.status = 'paid'
group by p.id
having coalesce(sum(pi.amount),0) <> p.amount
    or length(trim(coalesce(p.payment_reference,''))) = 0;

-- 4) Items linked to transactions that are not confirmed.
select
  p.payout_code,
  p.status as payout_status,
  t.id as commission_transaction_id,
  t.unit,
  t.transaction_status,
  pi.amount
from public.alnum_commission_payout_items pi
join public.alnum_commission_payouts p on p.id = pi.payout_id
join public.alnum_commission_transactions t on t.id = pi.commission_transaction_id
where t.transaction_status <> 'confirmed';

-- 5) Paid payouts with no item rows.
select p.id, p.payout_code, p.amount, p.payment_reference, p.paid_at
from public.alnum_commission_payouts p
where p.status = 'paid'
  and not exists (
    select 1 from public.alnum_commission_payout_items pi
    where pi.payout_id = p.id
  );

-- 6) Summary counts for quick review.
select
  (select count(*) from public.alnum_commission_transactions) as commission_transactions,
  (select count(*) from public.alnum_commission_payouts) as payouts,
  (select count(*) from public.alnum_commission_payouts where status = 'paid') as paid_payouts,
  (select count(*) from public.alnum_commission_payouts where status = 'cancelled') as cancelled_payouts,
  (select count(*) from public.alnum_commission_payout_items) as payout_items;
