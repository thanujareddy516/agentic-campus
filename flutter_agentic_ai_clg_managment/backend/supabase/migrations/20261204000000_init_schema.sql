-- =====================================================================
-- UniSphere: initial database schema (MVP: student + teacher, admin ready)
--
-- Adapted from Schedulify (github.com/gloooomed/Schedulify-App):
--   profiles, departments, courses, classrooms, timetable, enrolments.
-- Announcements from aasurjya; leave requests from AttendEase.
--
-- Attendance tables are NOT here: they belong to the attendance pair.
--
-- Security fix vs. Schedulify: students cannot change their own
-- role / department / IDs (Schedulify let any user make themselves admin).
--
-- Run once on a fresh project: Supabase dashboard -> SQL Editor -> paste -> Run.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------

create table public.departments (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  code        text unique,
  created_at  timestamptz not null default now()
);

create table public.profiles (
  id             uuid primary key references auth.users(id) on delete cascade,
  full_name      text,
  email          text unique,
  role           text not null default 'student'
                 check (role in ('student', 'teacher', 'admin')),
  department_id  uuid references public.departments(id) on delete set null,
  roll_number    text unique,   -- students
  employee_id    text unique,   -- teachers / admin
  semester       int,
  is_active      boolean not null default true,
  created_at     timestamptz not null default now()
);

create table public.courses (
  id             uuid primary key default gen_random_uuid(),
  code           text unique not null,
  name           text not null,
  department_id  uuid references public.departments(id) on delete set null,
  credits        int not null default 3,
  semester       int,
  created_at     timestamptz not null default now()
);

create table public.classrooms (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  building    text,
  capacity    int not null default 60,
  created_at  timestamptz not null default now()
);

create table public.timetable_entries (
  id            uuid primary key default gen_random_uuid(),
  course_id     uuid not null references public.courses(id) on delete cascade,
  faculty_id    uuid not null references public.profiles(id) on delete cascade,
  classroom_id  uuid references public.classrooms(id) on delete set null,
  day_of_week   smallint not null check (day_of_week between 1 and 7), -- 1 = Monday
  start_time    time not null,
  end_time      time not null,
  check (end_time > start_time)
);
create index idx_tte_faculty on public.timetable_entries (faculty_id);
create index idx_tte_course  on public.timetable_entries (course_id);

create table public.student_enrollments (
  id          uuid primary key default gen_random_uuid(),
  student_id  uuid not null references public.profiles(id) on delete cascade,
  course_id   uuid not null references public.courses(id) on delete cascade,
  status      text not null default 'active' check (status in ('active', 'dropped')),
  created_at  timestamptz not null default now(),
  unique (student_id, course_id)
);
create index idx_enrol_course on public.student_enrollments (course_id);

-- course_id null = announcement for everyone.
create table public.announcements (
  id          uuid primary key default gen_random_uuid(),
  author_id   uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  course_id   uuid references public.courses(id) on delete cascade,
  title       text not null,
  body        text not null,
  created_at  timestamptz not null default now()
);
create index idx_announcements_created on public.announcements (created_at desc);

create table public.leave_requests (
  id           uuid primary key default gen_random_uuid(),
  student_id   uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  course_id    uuid references public.courses(id) on delete set null, -- null = all classes
  from_date    date not null,
  to_date      date not null,
  reason       text not null,
  status       text not null default 'pending'
               check (status in ('pending', 'approved', 'rejected')),
  reviewed_by  uuid references public.profiles(id) on delete set null,
  reviewed_at  timestamptz,
  review_note  text,
  created_at   timestamptz not null default now(),
  check (to_date >= from_date)
);
create index idx_leave_student on public.leave_requests (student_id);


-- ---------------------------------------------------------------------
-- 2. Helper functions (used by the security rules; SECURITY DEFINER avoids
--    the rule-recursion bug Schedulify had to fix in its migration 006)
-- ---------------------------------------------------------------------

create or replace function public.get_my_role()
returns text language sql stable security definer set search_path = public as $$
  select role from public.profiles where id = auth.uid() and is_active;
$$;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(public.get_my_role() = 'admin', false);
$$;

-- Does the logged-in teacher teach this course?
create or replace function public.is_course_teacher(p_course_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.get_my_role() = 'teacher' and exists (
    select 1 from public.timetable_entries
    where course_id = p_course_id and faculty_id = auth.uid()
  );
$$;

-- Is the logged-in student actively enrolled in this course?
create or replace function public.is_enrolled(p_course_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.student_enrollments
    where course_id = p_course_id and student_id = auth.uid() and status = 'active'
  );
$$;

-- Does the logged-in teacher teach this student in any course?
create or replace function public.teaches_student(p_student_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.get_my_role() = 'teacher' and exists (
    select 1
    from public.student_enrollments se
    join public.timetable_entries te on te.course_id = se.course_id
    where se.student_id = p_student_id and te.faculty_id = auth.uid()
  );
$$;


-- ---------------------------------------------------------------------
-- 3. Profile triggers
-- ---------------------------------------------------------------------

-- Every new login gets a profile. Role is always 'student'; only an admin
-- (or the SQL editor) can promote someone to teacher/admin.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, full_name)
  values (new.id, new.email,
          coalesce(new.raw_user_meta_data ->> 'full_name', split_part(new.email, '@', 1)))
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Fix for Schedulify bug: users could edit their own role.
create or replace function public.protect_profile_fields()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- auth.uid() is null in the SQL editor / service role: allow.
  if auth.uid() is not null and not public.is_admin() then
    if new.role          is distinct from old.role
    or new.is_active     is distinct from old.is_active
    or new.email         is distinct from old.email
    or new.department_id is distinct from old.department_id
    or new.roll_number   is distinct from old.roll_number
    or new.employee_id   is distinct from old.employee_id
    or new.semester      is distinct from old.semester then
      raise exception 'Only an admin can change role, status, email, department or IDs';
    end if;
  end if;
  return new;
end;
$$;

create trigger protect_profile_fields
  before update on public.profiles
  for each row execute function public.protect_profile_fields();


-- ---------------------------------------------------------------------
-- 4. Leave review function (the app and the AI agent call this)
-- ---------------------------------------------------------------------

-- Teacher approves / rejects a leave request (from AttendEase).
-- Course-specific leave: that course's teacher. Leave for all classes: any teacher.
create or replace function public.review_leave_request(
  p_leave_id  uuid,
  p_decision  text,
  p_note      text default null
)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_leave public.leave_requests%rowtype;
begin
  if p_decision not in ('approved', 'rejected') then
    return jsonb_build_object('success', false, 'error', 'invalid_decision');
  end if;

  select * into v_leave from public.leave_requests where id = p_leave_id;
  if not found then
    return jsonb_build_object('success', false, 'error', 'not_found');
  end if;
  if v_leave.status <> 'pending' then
    return jsonb_build_object('success', false, 'error', 'already_reviewed');
  end if;

  if not (public.is_admin()
          or (v_leave.course_id is not null and public.is_course_teacher(v_leave.course_id))
          or (v_leave.course_id is null and public.get_my_role() = 'teacher')) then
    return jsonb_build_object('success', false, 'error', 'not_allowed');
  end if;

  update public.leave_requests
     set status = p_decision, reviewed_by = auth.uid(), reviewed_at = now(), review_note = p_note
   where id = p_leave_id;

  return jsonb_build_object('success', true, 'status', p_decision);
end;
$$;


-- ---------------------------------------------------------------------
-- 5. Row-level security
-- ---------------------------------------------------------------------

alter table public.departments            enable row level security;
alter table public.profiles               enable row level security;
alter table public.courses                enable row level security;
alter table public.classrooms             enable row level security;
alter table public.timetable_entries      enable row level security;
alter table public.student_enrollments    enable row level security;
alter table public.announcements          enable row level security;
alter table public.leave_requests         enable row level security;

-- Reference data: any logged-in user reads, admin writes.
create policy departments_read  on public.departments       for select to authenticated using (true);
create policy departments_admin on public.departments       for all    to authenticated using (public.is_admin()) with check (public.is_admin());
create policy courses_read      on public.courses           for select to authenticated using (true);
create policy courses_admin     on public.courses           for all    to authenticated using (public.is_admin()) with check (public.is_admin());
create policy classrooms_read   on public.classrooms        for select to authenticated using (true);
create policy classrooms_admin  on public.classrooms        for all    to authenticated using (public.is_admin()) with check (public.is_admin());
create policy timetable_read    on public.timetable_entries for select to authenticated using (true);
create policy timetable_admin   on public.timetable_entries for all    to authenticated using (public.is_admin()) with check (public.is_admin());

-- Profiles: own, students you teach, admin all. Teachers' profiles are visible
-- to everyone logged in (so students can see who teaches them).
create policy profiles_read on public.profiles for select to authenticated
  using (id = auth.uid() or role in ('teacher', 'admin')
         or public.teaches_student(id) or public.is_admin());
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());   -- protected fields: see trigger
create policy profiles_admin on public.profiles for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Enrolments: own, your course's teacher, admin.
create policy enrollments_read on public.student_enrollments for select to authenticated
  using (student_id = auth.uid() or public.is_course_teacher(course_id) or public.is_admin());
create policy enrollments_admin on public.student_enrollments for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Announcements: everyone sees general ones; course ones go to that course.
create policy announcements_read on public.announcements for select to authenticated
  using (course_id is null or public.is_enrolled(course_id) or public.is_course_teacher(course_id)
         or author_id = auth.uid() or public.is_admin());
create policy announcements_insert on public.announcements for insert to authenticated
  with check (author_id = auth.uid() and (
    public.is_admin()
    or (public.get_my_role() = 'teacher' and (course_id is null or public.is_course_teacher(course_id)))));
create policy announcements_update on public.announcements for update to authenticated
  using (author_id = auth.uid() or public.is_admin())
  with check (author_id = auth.uid() or public.is_admin());
create policy announcements_delete on public.announcements for delete to authenticated
  using (author_id = auth.uid() or public.is_admin());

-- Leave: student creates and sees own; reviewers see what they can review.
create policy leave_read on public.leave_requests for select to authenticated
  using (student_id = auth.uid() or public.is_admin()
         or (course_id is not null and public.is_course_teacher(course_id))
         or (course_id is null and public.get_my_role() = 'teacher'));
create policy leave_insert on public.leave_requests for insert to authenticated
  with check (student_id = auth.uid() and status = 'pending'
              and reviewed_by is null and public.get_my_role() = 'student');
create policy leave_delete_pending on public.leave_requests for delete to authenticated
  using (student_id = auth.uid() and status = 'pending');


-- ---------------------------------------------------------------------
-- 6. Function permissions: logged-in users only (not anonymous)
-- ---------------------------------------------------------------------

revoke execute on function
  public.get_my_role(), public.is_admin(), public.is_course_teacher(uuid),
  public.is_enrolled(uuid), public.teaches_student(uuid), public.review_leave_request(uuid, text, text)
from public, anon;

grant execute on function
  public.get_my_role(), public.is_admin(), public.is_course_teacher(uuid),
  public.is_enrolled(uuid), public.teaches_student(uuid), public.review_leave_request(uuid, text, text)
to authenticated;

-- Trigger-only functions: nobody calls these directly.
revoke execute on function public.handle_new_user(), public.protect_profile_fields()
from public, anon, authenticated;
