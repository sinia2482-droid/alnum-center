-- Link ALNUM SHOP partner applications to verified Supabase Auth accounts.
-- Existing applications remain intact; legacy applications have applicant_user_id = NULL.
alter table public.alnum_partner_applications
  add column if not exists applicant_user_id uuid references auth.users(id) on delete set null;

alter table public.alnum_shop_stores
  add column if not exists source_application_id uuid references public.alnum_partner_applications(id) on delete set null;

create unique index if not exists alnum_shop_stores_source_application_uidx
  on public.alnum_shop_stores(source_application_id)
  where source_application_id is not null;

drop policy if exists "Public submits pending ALNUM partner applications"
  on public.alnum_partner_applications;
drop policy if exists "Signed-in applicants submit their own pending application"
  on public.alnum_partner_applications;

create policy "Applicants submit pending ALNUM partner applications"
on public.alnum_partner_applications
for insert to anon, authenticated
with check (
  status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
  and unit in ('shop','digital','nutrition')
  and length(trim(business_name)) between 2 and 100
  and length(trim(owner_name)) between 2 and 100
  and length(trim(whatsapp)) between 8 and 24
  and (
    applicant_user_id = (select auth.uid())
    or (
      applicant_user_id is null
      and (
        unit in ('digital','nutrition')
        or (unit = 'shop' and (select auth.uid()) is null)
      )
    )
  )
);

-- Public store-listing policies call this boolean-only security-definer helper.
-- It reveals no user data; anon receives false because auth.uid() is NULL.
grant execute on function public.alnum_shop_is_admin() to anon, authenticated;
