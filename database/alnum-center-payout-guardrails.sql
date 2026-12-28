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
  v_exclude_item_id uuid;
begin
  v_exclude_item_id := null;
  if TG_OP = 'UPDATE' then
    v_exclude_item_id := OLD.id;
    if NEW.payout_id <> OLD.payout_id
       or NEW.commission_transaction_id <> OLD.commission_transaction_id then
      raise exception 'Move an allocation by deleting the draft item and inserting a new item';
    end if;
  end if;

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

  select p.status, p.beneficiary_type, p.beneficiary_ref, p.amount
    into v_payout_status, v_payout_type, v_payout_ref, v_payout_amount
  from public.alnum_commission_payouts p
  where p.id = NEW.payout_id
  for update;

  if not found then
    raise exception 'Payout does not exist';
  end if;
  if v_payout_status in ('cancelled','paid') then
    raise exception 'Cannot add or change items for a cancelled or paid payout';
  end if;

  select t.beneficiary_type, t.beneficiary_ref, t.beneficiary_amount
    into v_beneficiary_type, v_beneficiary_ref, v_entitlement
  from public.alnum_commission_transactions t
  where t.id = NEW.commission_transaction_id
    and t.transaction_status = 'confirmed'
  for update;

  if not found then
    raise exception 'Confirmed commission transaction does not exist';
  end if;
  if v_payout_type <> v_beneficiary_type or v_payout_ref <> v_beneficiary_ref then
    raise exception 'Payout beneficiary does not match commission entitlement';
  end if;

  select coalesce(sum(pi.amount), 0)::numeric(14,2)
    into v_payout_allocated
  from public.alnum_commission_payout_items pi
  where pi.payout_id = NEW.payout_id
    and pi.id is distinct from v_exclude_item_id;

  if v_payout_allocated + NEW.amount > v_payout_amount then
    raise exception 'Payout item total exceeds payout amount';
  end if;

  select coalesce(sum(pi.amount), 0)::numeric(14,2)
    into v_allocated
  from public.alnum_commission_payout_items pi
  join public.alnum_commission_payouts p on p.id = pi.payout_id
  where pi.commission_transaction_id = NEW.commission_transaction_id
    and p.status <> 'cancelled'
    and pi.id is distinct from v_exclude_item_id;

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
  v_item_mismatch boolean;
begin
  if TG_OP = 'INSERT' then
    if NEW.status = 'paid' then
      raise exception 'Create payout as draft; allocate items and verify transfer before marking paid';
    end if;
    return NEW;
  end if;

  if TG_OP = 'DELETE' then
    if OLD.status = 'paid' then
      raise exception 'Paid payout cannot be deleted; use a separate correction or reversal process';
    end if;
    return OLD;
  end if;

  if OLD.status = 'cancelled' and NEW is distinct from OLD then
    raise exception 'Cancelled payout is terminal; create a new payout instead of reopening it';
  end if;

  if OLD.status = 'paid' then
    if NEW is distinct from OLD then
      raise exception 'Paid payout is immutable; use a separate correction or reversal process';
    end if;
    return NEW;
  end if;

  select coalesce(sum(pi.amount), 0)::numeric(14,2),
         coalesce(bool_or(
           t.beneficiary_type <> NEW.beneficiary_type
           or t.beneficiary_ref <> NEW.beneficiary_ref
         ), false)
    into v_allocated, v_item_mismatch
  from public.alnum_commission_payout_items pi
  join public.alnum_commission_transactions t
    on t.id = pi.commission_transaction_id
  where pi.payout_id = NEW.id;

  if v_allocated > NEW.amount then
    raise exception 'Payout amount cannot be lower than its allocated items';
  end if;
  if v_item_mismatch then
    raise exception 'Payout beneficiary cannot change while allocated items exist';
  end if;

  if NEW.status = 'paid' and OLD.status <> 'paid' then
    if OLD.status <> 'approved' then
      raise exception 'Only an approved payout can be marked paid';
    end if;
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
before insert or update or delete on public.alnum_commission_payouts
for each row execute function public.alnum_guard_commission_payout_update();

revoke all on function public.alnum_guard_commission_payout_item() from public, anon, authenticated;
revoke all on function public.alnum_guard_commission_payout_update() from public, anon, authenticated;

comment on function public.alnum_guard_commission_payout_item() is
  'Rejects payout allocations that exceed a payout amount or a beneficiary entitlement.';
comment on function public.alnum_guard_commission_payout_update() is
  'Requires complete allocation and a payment reference before payout status becomes paid; paid payouts are immutable.';
