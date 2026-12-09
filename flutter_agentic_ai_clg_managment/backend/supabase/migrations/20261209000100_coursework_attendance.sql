-- Course assignments, student submissions, course files, and saved attendance.
-- Run after the three existing UniSphere migrations.

-- Teachers can add schedule slots for courses already assigned to them.
drop policy if exists timetable_teacher_insert on public.timetable_entries;
drop policy if exists timetable_teacher_update on public.timetable_entries;
drop policy if exists timetable_teacher_delete on public.timetable_entries;

create policy timetable_teacher_insert on public.timetable_entries
  for insert to authenticated
  with check (
    public.get_my_role() = 'teacher'
    and faculty_id = auth.uid()
    and public.is_course_teacher(course_id)
  );

create policy timetable_teacher_update on public.timetable_entries
  for update to authenticated
  using (
    public.get_my_role() = 'teacher'
    and faculty_id = auth.uid()
    and public.is_course_teacher(course_id)
  )
  with check (
    public.get_my_role() = 'teacher'
    and faculty_id = auth.uid()
    and public.is_course_teacher(course_id)
  );

create policy timetable_teacher_delete on public.timetable_entries
  for delete to authenticated
  using (
    public.get_my_role() = 'teacher'
    and faculty_id = auth.uid()
    and public.is_course_teacher(course_id)
  );

-- A teacher may have several timetable entries for the same course.
create table public.assignments (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  created_by uuid not null default auth.uid() references public.profiles(id),
  title text not null check (length(trim(title)) between 1 and 160),
  description text not null default '',
  due_at timestamptz not null,
  created_at timestamptz not null default now()
);
create index assignments_course_due on public.assignments(course_id, due_at);

create table public.assignment_submissions (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.assignments(id) on delete cascade,
  student_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  response text not null default '',
  file_path text,
  submitted_at timestamptz not null default now(),
  grade numeric(5,2) check (grade is null or grade between 0 and 100),
  feedback text,
  graded_by uuid references public.profiles(id),
  graded_at timestamptz,
  unique (assignment_id, student_id),
  check (length(trim(response)) > 0 or file_path is not null)
);
create index assignment_submissions_assignment on public.assignment_submissions(assignment_id, submitted_at desc);

-- Students can edit their answer before review. Teachers can only update
-- review fields, and nobody can move a submission to another person or task.
create or replace function public.protect_assignment_submission()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.assignment_id is distinct from old.assignment_id
     or new.student_id is distinct from old.student_id then
    raise exception 'A submission cannot be moved to another student or assignment';
  end if;
  if public.get_my_role() = 'student'
     and (new.grade is distinct from old.grade
       or new.feedback is distinct from old.feedback
       or new.graded_by is distinct from old.graded_by
       or new.graded_at is distinct from old.graded_at) then
    raise exception 'Students cannot change assignment reviews';
  end if;
  if public.get_my_role() = 'teacher'
     and (new.response is distinct from old.response
       or new.file_path is distinct from old.file_path
       or new.submitted_at is distinct from old.submitted_at) then
    raise exception 'Teachers can review submissions but cannot edit student work';
  end if;
  return new;
end;
$$;
create trigger protect_assignment_submission
  before update on public.assignment_submissions
  for each row execute function public.protect_assignment_submission();

create table public.course_materials (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  uploaded_by uuid not null default auth.uid() references public.profiles(id),
  title text not null check (length(trim(title)) between 1 and 160),
  description text not null default '',
  original_file_name text not null,
  file_path text not null unique,
  created_at timestamptz not null default now()
);
create index course_materials_course_created on public.course_materials(course_id, created_at desc);

create table public.attendance_sessions (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  teacher_id uuid not null default auth.uid() references public.profiles(id),
  session_date date not null default current_date,
  opened_at timestamptz not null default now(),
  closed_at timestamptz
);
create index attendance_sessions_course_date on public.attendance_sessions(course_id, session_date desc);

create table public.attendance_records (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.attendance_sessions(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'absent' check (status in ('present', 'absent')),
  checked_in_at timestamptz,
  created_at timestamptz not null default now(),
  unique (session_id, student_id)
);
create index attendance_records_student on public.attendance_records(student_id, created_at desc);

alter table public.assignments enable row level security;
alter table public.assignment_submissions enable row level security;
alter table public.course_materials enable row level security;
alter table public.attendance_sessions enable row level security;
alter table public.attendance_records enable row level security;

create policy assignments_read on public.assignments
  for select to authenticated
  using (
    public.is_admin()
    or public.is_course_teacher(course_id)
    or public.is_enrolled(course_id)
  );
create policy assignments_create on public.assignments
  for insert to authenticated
  with check (
    created_by = auth.uid()
    and (public.is_admin() or public.is_course_teacher(course_id))
  );
create policy assignments_update on public.assignments
  for update to authenticated
  using (public.is_admin() or (created_by = auth.uid() and public.is_course_teacher(course_id)))
  with check (public.is_admin() or (created_by = auth.uid() and public.is_course_teacher(course_id)));
create policy assignments_delete on public.assignments
  for delete to authenticated
  using (public.is_admin() or (created_by = auth.uid() and public.is_course_teacher(course_id)));

create policy submissions_read on public.assignment_submissions
  for select to authenticated
  using (
    student_id = auth.uid()
    or public.is_admin()
    or exists (
      select 1 from public.assignments a
      where a.id = assignment_id and public.is_course_teacher(a.course_id)
    )
  );
create policy submissions_create on public.assignment_submissions
  for insert to authenticated
  with check (
    student_id = auth.uid()
    and grade is null
    and exists (
      select 1 from public.assignments a
      where a.id = assignment_id and public.is_enrolled(a.course_id)
    )
  );
create policy submissions_student_update on public.assignment_submissions
  for update to authenticated
  using (student_id = auth.uid() and grade is null)
  with check (student_id = auth.uid() and grade is null);
create policy submissions_teacher_grade on public.assignment_submissions
  for update to authenticated
  using (
    public.is_admin()
    or exists (
      select 1 from public.assignments a
      where a.id = assignment_id and public.is_course_teacher(a.course_id)
    )
  )
  with check (
    public.is_admin()
    or exists (
      select 1 from public.assignments a
      where a.id = assignment_id and public.is_course_teacher(a.course_id)
    )
  );
create policy submissions_admin_delete on public.assignment_submissions
  for delete to authenticated using (public.is_admin());

create policy course_materials_read on public.course_materials
  for select to authenticated
  using (
    public.is_admin()
    or public.is_course_teacher(course_id)
    or public.is_enrolled(course_id)
  );
create policy course_materials_create on public.course_materials
  for insert to authenticated
  with check (
    uploaded_by = auth.uid()
    and (public.is_admin() or public.is_course_teacher(course_id))
  );
create policy course_materials_update on public.course_materials
  for update to authenticated
  using (public.is_admin() or (uploaded_by = auth.uid() and public.is_course_teacher(course_id)))
  with check (public.is_admin() or (uploaded_by = auth.uid() and public.is_course_teacher(course_id)));
create policy course_materials_delete on public.course_materials
  for delete to authenticated
  using (public.is_admin() or (uploaded_by = auth.uid() and public.is_course_teacher(course_id)));

create policy attendance_sessions_read on public.attendance_sessions
  for select to authenticated
  using (public.is_admin() or teacher_id = auth.uid() or public.is_course_teacher(course_id));
create policy attendance_sessions_create on public.attendance_sessions
  for insert to authenticated
  with check (
    teacher_id = auth.uid()
    and (public.is_admin() or public.is_course_teacher(course_id))
  );
create policy attendance_sessions_update on public.attendance_sessions
  for update to authenticated
  using (public.is_admin() or teacher_id = auth.uid())
  with check (public.is_admin() or teacher_id = auth.uid());
create policy attendance_sessions_admin_delete on public.attendance_sessions
  for delete to authenticated using (public.is_admin());

create policy attendance_records_read on public.attendance_records
  for select to authenticated
  using (
    student_id = auth.uid()
    or public.is_admin()
    or exists (
      select 1 from public.attendance_sessions s
      where s.id = session_id
        and (s.teacher_id = auth.uid() or public.is_course_teacher(s.course_id))
    )
  );
create policy attendance_records_teacher_write on public.attendance_records
  for all to authenticated
  using (
    public.is_admin()
    or exists (
      select 1 from public.attendance_sessions s
      where s.id = session_id
        and (s.teacher_id = auth.uid() or public.is_course_teacher(s.course_id))
    )
  )
  with check (
    public.is_admin()
    or exists (
      select 1 from public.attendance_sessions s
      where s.id = session_id
        and (s.teacher_id = auth.uid() or public.is_course_teacher(s.course_id))
    )
  );

grant select, insert, update, delete on
  public.assignments,
  public.assignment_submissions,
  public.course_materials,
  public.attendance_sessions,
  public.attendance_records
to authenticated;

-- Files are private; signed links expire after one hour in the client.
insert into storage.buckets (id, name, public, file_size_limit)
values ('course-files', 'course-files', false, 20971520)
on conflict (id) do update
set public = false,
    file_size_limit = 20971520;

create policy course_files_read on storage.objects
  for select to authenticated
  using (
    bucket_id = 'course-files'
    and (
      (split_part(name, '/', 1) = 'materials'
        and (
          public.is_admin()
          or public.is_course_teacher(split_part(name, '/', 2)::uuid)
          or public.is_enrolled(split_part(name, '/', 2)::uuid)
        ))
      or (split_part(name, '/', 1) = 'submissions'
        and (
          public.is_admin()
          or split_part(name, '/', 3)::uuid = auth.uid()
          or public.is_course_teacher(split_part(name, '/', 2)::uuid)
        ))
    )
  );
create policy course_files_upload on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'course-files'
    and (
      (split_part(name, '/', 1) = 'materials'
        and (public.is_admin() or public.is_course_teacher(split_part(name, '/', 2)::uuid)))
      or (split_part(name, '/', 1) = 'submissions'
        and split_part(name, '/', 3)::uuid = auth.uid()
        and public.is_enrolled(split_part(name, '/', 2)::uuid))
    )
  );
create policy course_files_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'course-files'
    and (
      public.is_admin()
      or (split_part(name, '/', 1) = 'materials'
        and public.is_course_teacher(split_part(name, '/', 2)::uuid))
      or (split_part(name, '/', 1) = 'submissions'
        and split_part(name, '/', 3)::uuid = auth.uid())
    )
  );
