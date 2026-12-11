-- =====================================================================
-- UniSphere: make automatic enrolment respect the student's department.
--
-- Problem: when the Dean creates a student, the profile is created first
-- (no department yet), so the student was auto-enrolled in EVERY course.
-- The department was set a moment later, but the extra courses stayed.
--
-- Fix: remember which enrolments were added automatically
-- (auto_enrolled = true). When a student's department is set or changed,
-- automatic enrolments outside that department are removed and the
-- department's courses are added. Enrolments chosen on purpose (by the
-- Dean's course codes, the sample data or an admin) are never removed.
--
-- Run once, after 20261211000000_auto_enroll_students.sql.
-- =====================================================================

alter table public.student_enrollments
  add column if not exists auto_enrolled boolean not null default false;

-- The one-time enrolment in the previous migration only touched students
-- without a department (self sign-ups); those rows were automatic.
update public.student_enrollments e
   set auto_enrolled = true
  from public.profiles p
 where p.id = e.student_id and p.role = 'student' and p.department_id is null;

create or replace function public.auto_enroll_student()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- No longer a student (e.g. the Dean made this account a teacher).
  if tg_op = 'UPDATE' and old.role = 'student' and new.role <> 'student' then
    delete from public.student_enrollments where student_id = new.id;
    return new;
  end if;

  if new.role = 'student' and new.is_active then
    -- Department set or changed: drop AUTOMATIC enrolments outside it.
    if tg_op = 'UPDATE' and new.department_id is not null
       and new.department_id is distinct from old.department_id then
      delete from public.student_enrollments e
       using public.courses c
       where e.student_id = new.id
         and e.auto_enrolled
         and c.id = e.course_id
         and c.department_id is distinct from new.department_id;
    end if;

    -- Add every course with classes (in their department, if set).
    insert into public.student_enrollments (student_id, course_id, auto_enrolled)
    select new.id, c.id, true
    from public.courses c
    where exists (select 1 from public.timetable_entries t where t.course_id = c.id)
      and (new.department_id is null or c.department_id = new.department_id)
    on conflict (student_id, course_id) do nothing;
  end if;
  return new;
end;
$$;
