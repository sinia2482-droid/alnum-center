-- ALNUM CENTER WhatsApp Cloud API inbox
-- Run once in Supabase SQL Editor. Existing student/finance tables are untouched.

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
  using (lower(coalesce(auth.jwt() ->> 'email', '')) = 'sinia2482@gmail.com');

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
    and lower(coalesce(auth.jwt() ->> 'email', '')) = 'sinia2482@gmail.com'
  );
