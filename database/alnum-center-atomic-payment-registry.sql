-- ALNUM CENTER · ATOMIC PAYMENT REGISTRY + ORDER COMMISSION SNAPSHOT
-- DRAFT ONLY. NOT APPLIED TO SUPABASE.
-- Independent registry: does not rewrite existing app tables or legacy records.
-- Requires Supabase auth.role() and service_role. Review and test in staging first.

create table if not exists public.alnum_order_commission_snapshots (
  id uuid primary key default gen_random_uuid(),
  unit text not null check (unit in ('shop','nutrition')),
  order_id text not null,
  order_gross_idr bigint not null check (order_gross_idr > 0),
  commission_rate numeric(5,2) not null check (commission_rate between 0 and 100),
  commission_cap_idr bigint not null check (commission_cap_idr >= 0),
  beneficiary_ref text not null,
  beneficiary_name text not null,
  agreement_version text not null,
  created_at timestamptz not null default now(),
  created_by text not null,
  unique(unit, order_id),
  check (commission_cap_idr <= order_gross_idr)
);

create table if not exists public.alnum_verified_payment_events (
  id uuid primary key,
  unit text not null check (unit in ('shop','nutrition')),
  order_id text not null,
  payment_id text not null,
  provider text not null,
  provider_payment_id text,
  provider_event_id text,
  amount_idr bigint not null check (amount_idr > 0),
  currency text not null default 'IDR' check (currency = 'IDR'),
  verification_source text not null check (verification_source in ('provider_verified','admin_manual_verified','bank_reconciled')),
  verification_reference text not null,
  payload_hash text not null,
  verified_at timestamptz not null,
  created_at timestamptz not null default now(),
  unique(unit, payment_id),
  unique(id, unit, order_id)
);

create unique index if not exists alnum_payment_provider_event_unique
  on public.alnum_verified_payment_events(provider, provider_event_id)
  where provider_event_id is not null and provider_event_id <> '';

create unique index if not exists alnum_payment_provider_payment_unique
  on public.alnum_verified_payment_events(provider, provider_payment_id)
  where provider_payment_id is not null and provider_payment_id <> '';

create index if not exists alnum_verified_payment_order_idx
  on public.alnum_verified_payment_events(unit, order_id, verified_at);

create table if not exists public.alnum_payment_commission_allocations (
  id uuid primary key default gen_random_uuid(),
  payment_event_id uuid not null unique,
  unit text not null,
  order_id text not null,
  payment_id text not null,
  cumulative_verified_gross_idr bigint not null check (cumulative_verified_gross_idr > 0),
  commission_before_idr bigint not null check (commission_before_idr >= 0),
  commission_after_idr bigint not null check (commission_after_idr >= commission_before_idr),
  alnum_commission_idr bigint not null check (alnum_commission_idr >= 0),
  beneficiary_entitlement_idr bigint not null check (beneficiary_entitlement_idr >= 0),
  created_at timestamptz not null default now(),
  foreign key (payment_event_id, unit, order_id)
    references public.alnum_verified_payment_events(id, unit, order_id),
  unique(unit, payment_id),
  check (alnum_commission_idr + beneficiary_entitlement_idr > 0)
);

create table if not exists public.alnum_payment_event_audit (
  id uuid primary key default gen_random_uuid(),
  event_type text not null,
  unit text not null,
  order_id text not null,
  payment_id text not null,
  details jsonb not null default '{}'::jsonb
    check (jsonb_typeof(details) = 'object' and octet_length(details::text) <= 8000),
  created_at timestamptz not null default now()
);

create or replace function public.alnum_reject_snapshot_mutation()
returns trigger language plpgsql set search_path = ''
as $$
begin
  raise exception 'Order commission snapshot is immutable; use an audited correction workflow';
end;
$$;

drop trigger if exists alnum_snapshot_immutable on public.alnum_order_commission_snapshots;
create trigger alnum_snapshot_immutable
before update or delete on public.alnum_order_commission_snapshots
for each row execute function public.alnum_reject_snapshot_mutation();

alter table public.alnum_order_commission_snapshots enable row level security;
alter table public.alnum_verified_payment_events enable row level security;
alter table public.alnum_payment_commission_allocations enable row level security;
alter table public.alnum_payment_event_audit enable row level security;

revoke all on public.alnum_order_commission_snapshots from public, anon, authenticated;
revoke all on public.alnum_verified_payment_events from public, anon, authenticated;
revoke all on public.alnum_payment_commission_allocations from public, anon, authenticated;
revoke all on public.alnum_payment_event_audit from public, anon, authenticated;
grant all on public.alnum_order_commission_snapshots to service_role;
grant all on public.alnum_verified_payment_events to service_role;
grant all on public.alnum_payment_commission_allocations to service_role;
grant all on public.alnum_payment_event_audit to service_role;
revoke all on function public.alnum_reject_snapshot_mutation() from public, anon, authenticated;

create or replace function public.alnum_register_order_commission_snapshot(
  p_unit text, p_order_id text, p_order_gross_idr bigint, p_commission_rate numeric,
  p_beneficiary_ref text, p_beneficiary_name text, p_agreement_version text
)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare v_id uuid;
begin
  if coalesce(auth.role(), '') <> 'service_role' then raise exception 'Trusted server role required'; end if;
  if p_unit not in ('shop','nutrition') or nullif(trim(p_order_id),'') is null
     or p_order_gross_idr <= 0 or p_commission_rate < 0 or p_commission_rate > 100
     or nullif(trim(p_beneficiary_ref),'') is null or nullif(trim(p_beneficiary_name),'') is null
     or nullif(trim(p_agreement_version),'') is null then
    raise exception 'Invalid order snapshot input';
  end if;
  insert into public.alnum_order_commission_snapshots(
    unit,order_id,order_gross_idr,commission_rate,commission_cap_idr,
    beneficiary_ref,beneficiary_name,agreement_version,created_by
  ) values (
    p_unit,trim(p_order_id),p_order_gross_idr,p_commission_rate,
    round(p_order_gross_idr*p_commission_rate/100)::bigint,
    trim(p_beneficiary_ref),trim(p_beneficiary_name),trim(p_agreement_version),
    coalesce(auth.uid()::text,'service_role')
  ) on conflict(unit,order_id) do nothing returning id into v_id;

  if v_id is null then
    select id into v_id from public.alnum_order_commission_snapshots
    where unit=p_unit and order_id=trim(p_order_id)
      and order_gross_idr=p_order_gross_idr and commission_rate=p_commission_rate
      and beneficiary_ref=trim(p_beneficiary_ref) and beneficiary_name=trim(p_beneficiary_name)
      and agreement_version=trim(p_agreement_version);
    if v_id is null then raise exception 'Conflicting order snapshot exists; manual review required'; end if;
  end if;
  return v_id;
end;
$$;

create or replace function public.alnum_process_verified_installment(
  p_event_id uuid, p_unit text, p_order_id text, p_payment_id text,
  p_provider text, p_provider_payment_id text, p_provider_event_id text,
  p_amount_idr bigint, p_verification_source text, p_verification_reference text,
  p_payload_hash text, p_verified_at timestamptz
)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_snapshot public.alnum_order_commission_snapshots%rowtype;
  v_existing public.alnum_verified_payment_events%rowtype;
  v_paid_before bigint;
  v_paid_after bigint;
  v_commission_before bigint;
  v_commission_target bigint;
  v_commission_delta bigint;
  v_beneficiary_delta bigint;
begin
  if coalesce(auth.role(), '') <> 'service_role' then raise exception 'Trusted server role required'; end if;
  if p_event_id is null or p_unit not in ('shop','nutrition')
     or nullif(trim(p_order_id),'') is null or nullif(trim(p_payment_id),'') is null
     or nullif(trim(p_provider),'') is null or p_amount_idr <= 0
     or p_verification_source not in ('provider_verified','admin_manual_verified','bank_reconciled')
     or nullif(trim(p_verification_reference),'') is null
     or nullif(trim(p_payload_hash),'') is null or p_verified_at is null then
    raise exception 'Invalid verified payment event input';
  end if;

  select * into v_existing from public.alnum_verified_payment_events
  where unit=p_unit and payment_id=trim(p_payment_id);
  if found then
    if v_existing.order_id=trim(p_order_id) and v_existing.provider=trim(p_provider)
       and coalesce(v_existing.provider_payment_id,'')=coalesce(p_provider_payment_id,'')
       and coalesce(v_existing.provider_event_id,'')=coalesce(p_provider_event_id,'')
       and v_existing.amount_idr=p_amount_idr and v_existing.payload_hash=trim(p_payload_hash) then
      return jsonb_build_object('duplicate',true,'event_id',v_existing.id);
    end if;
    raise exception 'Payment ID replay conflict; manual review required';
  end if;

  select * into v_snapshot from public.alnum_order_commission_snapshots
  where unit=p_unit and order_id=trim(p_order_id) for update;
  if not found then raise exception 'Order commission snapshot not found'; end if;

  -- Recheck after acquiring the order lock: concurrent retries for the same
  -- payment ID now observe the committed first event and return idempotently.
  select * into v_existing from public.alnum_verified_payment_events
  where unit=p_unit and payment_id=trim(p_payment_id);
  if found then
    if v_existing.order_id=trim(p_order_id) and v_existing.provider=trim(p_provider)
       and coalesce(v_existing.provider_payment_id,'')=coalesce(p_provider_payment_id,'')
       and coalesce(v_existing.provider_event_id,'')=coalesce(p_provider_event_id,'')
       and v_existing.amount_idr=p_amount_idr and v_existing.payload_hash=trim(p_payload_hash) then
      return jsonb_build_object('duplicate',true,'event_id',v_existing.id);
    end if;
    raise exception 'Concurrent payment ID replay conflict; manual review required';
  end if;

  select coalesce(sum(amount_idr),0)::bigint into v_paid_before
  from public.alnum_verified_payment_events where unit=p_unit and order_id=trim(p_order_id);
  if v_paid_before+p_amount_idr>v_snapshot.order_gross_idr then
    raise exception 'Payment exceeds remaining order balance; held for review';
  end if;

  select coalesce(sum(alnum_commission_idr),0)::bigint into v_commission_before
  from public.alnum_payment_commission_allocations where unit=p_unit and order_id=trim(p_order_id);

  v_paid_after:=v_paid_before+p_amount_idr;
  v_commission_target:=least(round(v_paid_after*v_snapshot.commission_rate/100)::bigint,v_snapshot.commission_cap_idr);
  if v_commission_target<v_commission_before then raise exception 'Cumulative commission regression; manual review required'; end if;
  v_commission_delta:=v_commission_target-v_commission_before;
  v_beneficiary_delta:=p_amount_idr-v_commission_delta;
  if v_beneficiary_delta<0 then raise exception 'Invalid commission allocation; manual review required'; end if;

  insert into public.alnum_verified_payment_events(
    id,unit,order_id,payment_id,provider,provider_payment_id,provider_event_id,
    amount_idr,verification_source,verification_reference,payload_hash,verified_at
  ) values (
    p_event_id,p_unit,trim(p_order_id),trim(p_payment_id),trim(p_provider),
    nullif(trim(coalesce(p_provider_payment_id,'')),''),
    nullif(trim(coalesce(p_provider_event_id,'')),''),
    p_amount_idr,p_verification_source,trim(p_verification_reference),trim(p_payload_hash),p_verified_at
  );

  insert into public.alnum_payment_commission_allocations(
    payment_event_id,unit,order_id,payment_id,cumulative_verified_gross_idr,
    commission_before_idr,commission_after_idr,alnum_commission_idr,beneficiary_entitlement_idr
  ) values (
    p_event_id,p_unit,trim(p_order_id),trim(p_payment_id),v_paid_after,
    v_commission_before,v_commission_target,v_commission_delta,v_beneficiary_delta
  );

  insert into public.alnum_payment_event_audit(event_type,unit,order_id,payment_id,details)
  values ('verified_installment_processed',p_unit,trim(p_order_id),trim(p_payment_id),
    jsonb_build_object('event_id',p_event_id,'amount_idr',p_amount_idr,
      'cumulative_paid_idr',v_paid_after,'alnum_commission_idr',v_commission_delta,
      'beneficiary_entitlement_idr',v_beneficiary_delta,'commission_cumulative_target_idr',v_commission_target));

  return jsonb_build_object('duplicate',false,'event_id',p_event_id,
    'cumulative_paid_idr',v_paid_after,'alnum_commission_idr',v_commission_delta,
    'beneficiary_entitlement_idr',v_beneficiary_delta,
    'commission_cumulative_target_idr',v_commission_target);
end;
$$;

revoke all on function public.alnum_register_order_commission_snapshot(text,text,bigint,numeric,text,text,text) from public,anon,authenticated;
revoke all on function public.alnum_process_verified_installment(uuid,text,text,text,text,text,text,bigint,text,text,text,timestamptz) from public,anon,authenticated;
grant execute on function public.alnum_register_order_commission_snapshot(text,text,bigint,numeric,text,text,text) to service_role;
grant execute on function public.alnum_process_verified_installment(uuid,text,text,text,text,text,text,bigint,text,text,text,timestamptz) to service_role;

-- IMPORTANT: This allocation registry is not yet adapted to the legacy payout/commission
-- tables. Refund/reversal workflows are not implemented. Provider verification belongs
-- in a trusted Edge Function. Do not deploy before schema/security review and staging tests.
