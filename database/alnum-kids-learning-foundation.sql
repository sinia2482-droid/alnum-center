-- ALNUM KIDS: secure online learning foundation
-- DRAFT ONLY. This file is NOT applied to Supabase.
-- Review the project and backup data before running in Supabase SQL Editor.
-- Children are represented by parent/guardian-managed profiles; children do not
-- need independent email/password accounts in this first phase.
-- Never place a Supabase service_role key in browser/PWA code.

create extension if not exists pgcrypto;

create table if not exists public.alnum_kids_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create or replace function public.alnum_kids_is_admin()
returns boolean
language sql stable security definer
set search_path = public, auth
as $$
  select exists (
    select 1 from public.alnum_kids_admins a
    where a.user_id = auth.uid()
  );
$$;
revoke all on function public.alnum_kids_is_admin() from public;
grant execute on function public.alnum_kids_is_admin() to authenticated;

create table if not exists public.alnum_kids_guardians (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  whatsapp text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.alnum_kids_tutor_applications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  full_name text not null,
  whatsapp text not null,
  province text not null default '',
  city text not null default '',
  subjects text[] not null default '{}',
  service_modes text[] not null default '{}',
  qualification text not null default '',
  availability text not null default '',
  status text not null default 'pending'
    check (status in ('pending','approved','rejected','suspended')),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.alnum_kids_tutors (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  subjects text[] not null default '{}',
  service_modes text[] not null default '{}',
  province text not null default '',
  city text not null default '',
  is_verified boolean not null default false,
  is_active boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.alnum_kids_students (
  id uuid primary key default gen_random_uuid(),
  guardian_user_id uuid not null references auth.users(id) on delete restrict,
  full_name text not null,
  grade_level text not null default '',
  program text not null check (program in ('Smart','Ceria','Calistung','Math','English')),
  status text not null default 'pending'
    check (status in ('pending','active','paused','completed')),
  guardian_consent_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table if not exists public.alnum_kids_enrollments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.alnum_kids_students(id) on delete cascade,
  service_mode text not null
    check (service_mode in ('in_person','online','private')),
  program text not null check (program in ('Smart','Ceria','Calistung','Math','English')),
  tutor_user_id uuid references public.alnum_kids_tutors(user_id) on delete set null,
  schedule_text text not null default '',
  fee_amount numeric(12,2) not null default 0 check (fee_amount >= 0),
  status text not null default 'pending'
    check (status in ('pending','confirmed','active','completed','cancelled')),
  created_at timestamptz not null default now()
);

create table if not exists public.alnum_kids_private_requests (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.alnum_kids_students(id) on delete cascade,
  guardian_user_id uuid not null references auth.users(id) on delete restrict,
  province text not null default '',
  city text not null default '',
  location_notes text not null default '',
  preferred_schedule text not null default '',
  tutor_user_id uuid references public.alnum_kids_tutors(user_id) on delete set null,
  fee_amount numeric(12,2) not null default 0 check (fee_amount >= 0),
  status text not null default 'pending'
    check (status in ('pending','matching_tutor','confirmed','completed','cancelled')),
  created_at timestamptz not null default now()
);

create table if not exists public.alnum_kids_online_sessions (
  id uuid primary key default gen_random_uuid(),
  enrollment_id uuid not null references public.alnum_kids_enrollments(id) on delete cascade,
  tutor_user_id uuid not null references public.alnum_kids_tutors(user_id) on delete restrict,
  starts_at timestamptz not null,
  topic text not null default '',
  meeting_url text not null default '',
  status text not null default 'scheduled'
    check (status in ('scheduled','completed','cancelled')),
  created_at timestamptz not null default now()
);

create table if not exists public.alnum_kids_attendance (
  id uuid primary key default gen_random_uuid(),
  enrollment_id uuid not null references public.alnum_kids_enrollments(id) on delete cascade,
  session_id uuid references public.alnum_kids_online_sessions(id) on delete set null,
  student_id uuid not null references public.alnum_kids_students(id) on delete cascade,
  tutor_user_id uuid references public.alnum_kids_tutors(user_id) on delete set null,
  attended_at timestamptz not null default now(),
  attendance_status text not null default 'present'
    check (attendance_status in ('present','absent','excused')),
  tutor_note text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists alnum_kids_students_guardian_idx
  on public.alnum_kids_students(guardian_user_id, created_at desc);
create index if not exists alnum_kids_enrollments_student_idx
  on public.alnum_kids_enrollments(student_id, created_at desc);
create index if not exists alnum_kids_enrollments_tutor_idx
  on public.alnum_kids_enrollments(tutor_user_id, status);
create index if not exists alnum_kids_private_requests_guardian_idx
  on public.alnum_kids_private_requests(guardian_user_id, created_at desc);
create index if not exists alnum_kids_online_sessions_tutor_idx
  on public.alnum_kids_online_sessions(tutor_user_id, starts_at);
create index if not exists alnum_kids_attendance_student_idx
  on public.alnum_kids_attendance(student_id, attended_at desc);

alter table public.alnum_kids_admins enable row level security;
alter table public.alnum_kids_guardians enable row level security;
alter table public.alnum_kids_tutor_applications enable row level security;
alter table public.alnum_kids_tutors enable row level security;
alter table public.alnum_kids_students enable row level security;
alter table public.alnum_kids_enrollments enable row level security;
alter table public.alnum_kids_private_requests enable row level security;
alter table public.alnum_kids_online_sessions enable row level security;
alter table public.alnum_kids_attendance enable row level security;

drop policy if exists "ALNUM KIDS admins read admin list" on public.alnum_kids_admins;
create policy "ALNUM KIDS admins read admin list"
  on public.alnum_kids_admins for select to authenticated
  using (public.alnum_kids_is_admin());
drop policy if exists "ALNUM KIDS admins manage guardians" on public.alnum_kids_guardians;
create policy "ALNUM KIDS admins manage guardians"
  on public.alnum_kids_guardians for all to authenticated
  using (public.alnum_kids_is_admin()) with check (public.alnum_kids_is_admin());
drop policy if exists "Guardians manage own profile" on public.alnum_kids_guardians;
create policy "Guardians manage own profile"
  on public.alnum_kids_guardians for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "Applicants submit own tutor application" on public.alnum_kids_tutor_applications;
create policy "Applicants submit own tutor application"
  on public.alnum_kids_tutor_applications for insert to authenticated
  with check (user_id = auth.uid() and status = 'pending');
drop policy if exists "Applicants read own tutor application" on public.alnum_kids_tutor_applications;
create policy "Applicants read own tutor application"
  on public.alnum_kids_tutor_applications for select to authenticated
  using (user_id = auth.uid() or public.alnum_kids_is_admin());
drop policy if exists "ALNUM KIDS admins review tutor applications" on public.alnum_kids_tutor_applications;
create policy "ALNUM KIDS admins review tutor applications"
  on public.alnum_kids_tutor_applications for all to authenticated
  using (public.alnum_kids_is_admin()) with check (public.alnum_kids_is_admin());

drop policy if exists "Verified tutors are publicly listed" on public.alnum_kids_tutors;
create policy "Verified tutors are publicly listed"
  on public.alnum_kids_tutors for select to anon, authenticated
  using (is_verified = true and is_active = true);
drop policy if exists "Tutors read own profile" on public.alnum_kids_tutors;
create policy "Tutors read own profile"
  on public.alnum_kids_tutors for select to authenticated
  using (user_id = auth.uid() or public.alnum_kids_is_admin());
drop policy if exists "ALNUM KIDS admins manage tutors" on public.alnum_kids_tutors;
create policy "ALNUM KIDS admins manage tutors"
  on public.alnum_kids_tutors for all to authenticated
  using (public.alnum_kids_is_admin()) with check (public.alnum_kids_is_admin());

drop policy if exists "Guardians manage own student profiles" on public.alnum_kids_students;
drop policy if exists "Guardians read own student profiles" on public.alnum_kids_students;
create policy "Guardians read own student profiles"
  on public.alnum_kids_students for select to authenticated
  using (guardian_user_id = auth.uid() or public.alnum_kids_is_admin());
drop policy if exists "Guardians register own child as pending" on public.alnum_kids_students;
create policy "Guardians register own child as pending"
  on public.alnum_kids_students for insert to authenticated
  with check (guardian_user_id = auth.uid() and status = 'pending');
drop policy if exists "ALNUM KIDS admins manage student profiles" on public.alnum_kids_students;
create policy "ALNUM KIDS admins manage student profiles"
  on public.alnum_kids_students for all to authenticated
  using (public.alnum_kids_is_admin()) with check (public.alnum_kids_is_admin());

drop policy if exists "Guardians and assigned tutors read enrollments" on public.alnum_kids_enrollments;
create policy "Guardians and assigned tutors read enrollments"
  on public.alnum_kids_enrollments for select to authenticated
  using (
    public.alnum_kids_is_admin()
    or exists (select 1 from public.alnum_kids_students s
      where s.id = student_id and s.guardian_user_id = auth.uid())
    or tutor_user_id = auth.uid()
  );
drop policy if exists "Guardians request enrollment for own child" on public.alnum_kids_enrollments;
create policy "Guardians request enrollment for own child"
  on public.alnum_kids_enrollments for insert to authenticated
  with check (
    status = 'pending' and tutor_user_id is null
    and exists (select 1 from public.alnum_kids_students s
      where s.id = student_id and s.guardian_user_id = auth.uid())
  );
drop policy if exists "ALNUM KIDS admins manage enrollments" on public.alnum_kids_enrollments;
create policy "ALNUM KIDS admins manage enrollments"
  on public.alnum_kids_enrollments for all to authenticated
  using (public.alnum_kids_is_admin()) with check (public.alnum_kids_is_admin());

drop policy if exists "Guardians create and read own private requests" on public.alnum_kids_private_requests;
create policy "Guardians create and read own private requests"
  on public.alnum_kids_private_requests for select to authenticated
  using (guardian_user_id = auth.uid() or public.alnum_kids_is_admin()
    or tutor_user_id = auth.uid());
drop policy if exists "Guardians submit private request for own child" on public.alnum_kids_private_requests;
create policy "Guardians submit private request for own child"
  on public.alnum_kids_private_requests for insert to authenticated
  with check (guardian_user_id = auth.uid() and exists (
    select 1 from public.alnum_kids_students s
    where s.id = student_id and s.guardian_user_id = auth.uid()
  ));
drop policy if exists "ALNUM KIDS admins manage private requests" on public.alnum_kids_private_requests;
create policy "ALNUM KIDS admins manage private requests"
  on public.alnum_kids_private_requests for all to authenticated
  using (public.alnum_kids_is_admin()) with check (public.alnum_kids_is_admin());

drop policy if exists "Guardians and assigned tutors read online sessions" on public.alnum_kids_online_sessions;
create policy "Guardians and assigned tutors read online sessions"
  on public.alnum_kids_online_sessions for select to authenticated
  using (
    public.alnum_kids_is_admin() or tutor_user_id = auth.uid()
    or exists (
      select 1 from public.alnum_kids_enrollments e
      join public.alnum_kids_students s on s.id = e.student_id
      where e.id = enrollment_id and s.guardian_user_id = auth.uid()
    )
  );
drop policy if exists "ALNUM KIDS admins manage online sessions" on public.alnum_kids_online_sessions;
create policy "ALNUM KIDS admins manage online sessions"
  on public.alnum_kids_online_sessions for all to authenticated
  using (public.alnum_kids_is_admin()) with check (public.alnum_kids_is_admin());

drop policy if exists "Guardians and assigned tutors read attendance" on public.alnum_kids_attendance;
create policy "Guardians and assigned tutors read attendance"
  on public.alnum_kids_attendance for select to authenticated
  using (
    public.alnum_kids_is_admin()
    or exists (select 1 from public.alnum_kids_students s
      where s.id = student_id and s.guardian_user_id = auth.uid())
    or exists (select 1 from public.alnum_kids_enrollments e
      where e.id = enrollment_id and e.tutor_user_id = auth.uid())
  );
drop policy if exists "Assigned tutors record attendance" on public.alnum_kids_attendance;
create policy "Assigned tutors record attendance"
  on public.alnum_kids_attendance for insert to authenticated
  with check (
    tutor_user_id = auth.uid()
    and exists (select 1 from public.alnum_kids_enrollments e
      where e.id = enrollment_id and e.student_id = student_id
        and e.tutor_user_id = auth.uid() and e.status in ('confirmed','active'))
  );
drop policy if exists "ALNUM KIDS admins manage attendance" on public.alnum_kids_attendance;
create policy "ALNUM KIDS admins manage attendance"
  on public.alnum_kids_attendance for all to authenticated
  using (public.alnum_kids_is_admin()) with check (public.alnum_kids_is_admin());

-- IMPORTANT MANUAL SETUP AFTER REVIEW:
-- 1. Create the manager account in Supabase Authentication.
-- 2. Add its verified auth.users UUID to public.alnum_kids_admins.
-- 3. Do not grant admin by editable user metadata or public signup.
-- 4. Configure email verification and password reset in Supabase Auth.
-- 5. Test every RLS policy with separate guardian, tutor, and manager accounts.
-- 6. Keep existing ALNUM CENTER localStorage records and cloud backup untouched.
