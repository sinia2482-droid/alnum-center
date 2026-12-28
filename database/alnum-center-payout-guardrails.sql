-- ALNUM CENTER · PAYOUT ALLOCATION GUARDRAILS
-- DRAFT ONLY. Review with the live schema and apply only after a verified backup.
-- Prerequisite: database/alnum-center-commission-ledger.sql
--
-- Protects beneficiary entitlements against over-allocation, mismatched payees,
-- edits to paid payouts, and payouts marked paid without a fully allocated amount.
-- Existing rows are not rewritten. Validate existing allocations before applying.

create or replace function public.alnum_guard_commission_payout_item()
returns trigger
language plpgsql
security definer
set search_path = ''
as $alnum_guard_payout_item$
declare
  v_payout_status text;
  v_payout_type text;
  v_payout_ref text;
  v_payout_amount numeric(14,2);
  v_beneficiary_type text;
  v_beneficiary_ref text;
  v_entitlement numeric(14,2);
  v_allocated numeric(14,2);
  v_payout_allocated numeric(14,2);
  v_id uuid;
begin
  if TG_OP <> 'INSERT' then
    select p.status into v_payout_status
    from public.alnum_commission_payouts p
    where p.id = OLD.payout_id
    for update;

    if v_payout_status = 'paid' then
      raise exception 'Items in a paid payout are immutable';
    end if;
  end if;

  if TG_OP = 'DELETE' then
    return OLD;
  end if;

  -- Lock payout and entitlement rows. The entitlement row lock serializes
  -- concurrent allocations against the same commission transaction.
  select p.status, p.beneficiary_type, p.beneficiary_ref, p.amount
    into v_payout_status, v_payout_type, v_payout_ref, v_payout_amount
  from public.alnum_commission_payouts p
  where p.id = NEW.payout_id
  for update;

  if not found then
    raise exception 'Payout does not exist';
  end if;
  if v_payout_status = 'cancelled' or v_payout_status = 'paid' then
    raise exception 'Cannot add or change items for a cancelled or paid payout';
  end if;

  select t.beneficiary_type, t.beneficiary_ref, t.beneficiary_amount
    into v_beneficiary_type, v_beneficiary_ref, v_entitlement
  from public.alnum_commission_transactions t
  where t.id = NEW.commission_transaction_id
  for update;

  if not found then
    raise exception 'Commission transaction does not exist';
  end if;
  if v_payout_type <> v_beneficiary_type or v_payout_ref <> v_beneficiary_ref then
    raise exception 'Payout beneficiary does not match commission entitlement';
  end if;

  select coalesce(sum(pi.amount), 0)::numeric(14,2)
    into v_payout_allocated
  from public.alnum_commission_payout_items pi
  where pi.payout_id = NEW.payout_id
    and (TG_OP <> 'UPDATE' or pi.id <> OLD.id);

  if v_payout_allocated + NEW.amount > v_payout_amount then
    raise exception 'Payout item total exceeds payout amount';
  end if;

  select coalesce(sum(pi.amount), 0)::numeric(14,2)
    into v_allocated
  from public.alnum_commission_payout_items pi
  join public.alnum_commission_payouts p on p.id = pi.payout_id
  where pi.commission_transaction_id = NEW.commission_transaction_id
    and p.status <> 'cancelled'
    and (TG_OP <> 'UPDATE' or pi.id <> OLD.id);

  if v_allocated + NEW.amount > v_entitlement then
    raise exception 'Allocation exceeds beneficiary entitlement';
  end if;

  return NEW;
end;
$alnum_guard_payout_item$;

drop trigger if exists alnum_guard_commission_payout_item
  on public.alnum_commission_payout_items;
create trigger alnum_guard_commission_payout_item
before insert or update or delete on public.alnum_commission_payout_items
for each row execute function public.alnum_guard_commission_payout_item();

create or replace function public.alnum_guard_commission_payout_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $alnum_guard_payout_update$
declare
  v_allocated numeric(14,2);
begin
  if OLD.status = 'paid' then
    if NEW.status <> 'paid'
       or NEW.amount <> OLD.amount
       or NEW.beneficiary_type <> OLD.beneficiary_type
       or NEW.beneficiary_ref <> OLD.beneficiary_ref
       or NEW.beneficiary_name <> OLD.beneficiary_name then
      raise exception 'Paid payout is immutable; use a separate correction or reversal process';
    end if;
  end if;

  if NEW.status = 'paid' and OLD.status <> 'paid' then
    select coalesce(sum(pi.amount), 0)::numeric(14,2)
      into v_allocated
    from public.alnum_commission_payout_items pi
    where pi.payout_id = NEW.id;

    if v_allocated <> NEW.amount then
      raise exception 'A payout can be marked paid only when allocated items equal the payout amount';
    end if;
    if length(trim(coalesce(NEW.payment_reference, ''))) = 0 then
      raise exception 'Payment reference is required before marking a payout paid';
    end if;
    if NEW.paid_at is null then
      NEW.paid_at := now();
    end if;
  end if;

  return NEW;
end;
$alnum_guard_payout_update$;

drop trigger if exists alnum_guard_commission_payout_update
  on public.alnum_commission_payouts;
create trigger alnum_guard_commission_payout_update
before update on public.alnum_commission_payouts
for each row execute function public.alnum_guard_commission_payout_update();

revoke all on function public.alnum_guard_commission_payout_item() from public, anon, authenticated;
revoke all on function public.alnum_guard_commission_payout_update() from public, anon, authenticated;

comment on function public.alnum_guard_commission_payout_item() is
  'Rejects payout allocations that exceed a payout amount or a beneficiary entitlement.';
comment on function public.alnum_guard_commission_payout_update() is
  'Requires complete allocation and a payment reference before payout status becomes paid.';
