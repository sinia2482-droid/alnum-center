-- ALNUM CENTER WhatsApp Cloud API inbox
-- PREREQUISITE: review and apply database/alnum-center-identity-access.sql first,
-- then register the manager's existing Supabase Auth UUID in
-- public.alnum_center_admins. Without that bootstrap, the admin policy below
-- denies access to everyone and this migration cannot run if the helper is absent.
-- Apply this file only after the prerequisite is verified.
-- Existing student/finance tables are untouched.
--
-- Security: the inbox and private media are readable only by the central
-- ALNUM CENTER administrator. Webhook writes use the Supabase service-role
-- key on the server only; never expose that key in browser/PWA code.

create table if not exists public.alnum_whatsapp_messages (
  id uuid primary key default gen_random_uuid(),
  whatsapp_message_id text not null unique,
  sender_phone text not null default '',
  sender_name text not null default '',
  message_text text not null default '',
  message_time timestamptz not null default now(),
  device_name text not null default 'WhatsApp Business',
  source text not null default 'WhatsApp Cloud API',
  media jsonb,
  media_error text,
  raw_message_type text,
  created_at timestamptz not null default now()
);

create index if not exists alnum_whatsapp_messages_time_idx
  on public.alnum_whatsapp_messages (message_time desc);

alter table public.alnum_whatsapp_messages enable row level security;

drop policy if exists "ALNUM signed-in manager reads WhatsApp inbox"
  on public.alnum_whatsapp_messages;
create policy "ALNUM signed-in manager reads WhatsApp inbox"
  on public.alnum_whatsapp_messages
  for select to authenticated
  using (public.alnum_center_is_admin());

-- Webhook writes with Supabase service-role key; never expose that key in the app.
insert into storage.buckets (id, name, public, file_size_limit)
values ('alnum-media', 'alnum-media', false, 20971520)
on conflict (id) do nothing;

drop policy if exists "ALNUM signed-in manager reads WhatsApp media"
  on storage.objects;
create policy "ALNUM signed-in manager reads WhatsApp media"
  on storage.objects
  for select to authenticated
  using (
    bucket_id = 'alnum-media'
    and public.alnum_center_is_admin()
  );
