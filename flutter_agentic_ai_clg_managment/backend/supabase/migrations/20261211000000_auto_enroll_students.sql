-- =====================================================================
-- UniSphere: automatically enrol new students in courses.
--
-- Without this, a newly created student sees empty screens (no courses,
-- timetable, announcements for courses, etc.). Idea from Schedulify's
-- auto_enroll_on_student_create.
--
-- Rule: a student is enrolled in every course that has classes in the
-- timetable, limited to their own department when one is set.
--   - runs when a student profile is created (sign-up, or the Dean
--     creating an account), and when a profile becomes a student or
--     changes department
--   - if someone stops being a student (e.g. made a teacher), their
--     student enrolments are removed
--   - students who already have no courses are enrolled once, below
--
-- Run once: SQL Editor -> paste -> Run.
-- =====================================================================

create or replace function public.auto_enroll_student()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- No longer a student (e.g. the Dean made this account a teacher).
  if tg_op = 'UPDATE' and old.role = 'student' and new.role <> 'student' then
    delete from public.student_enrollments where student_id = new.id;
    return new;
  end if;

  if new.role = 'student' and new.is_active then
    insert into public.student_enrollments (student_id, course_id)
    select new.id, c.id
    from public.courses c
    where exists (select 1 from public.timetable_entries t where t.course_id = c.id)
      and (new.department_id is null or c.department_id = new.department_id)
    on conflict (student_id, course_id) do nothing;
  end if;
  return new;
end;
$$;

drop trigger if exists auto_enroll_student on public.profiles;
create trigger auto_enroll_student
  after insert or update of role, department_id, is_active on public.profiles
  for each row execute function public.auto_enroll_student();

revoke execute on function public.auto_enroll_student() from public, anon, authenticated;

-- One-time: enrol existing active students who have no courses at all.
insert into public.student_enrollments (student_id, course_id)
select p.id, c.id
from public.profiles p
join public.courses c
  on exists (select 1 from public.timetable_entries t where t.course_id = c.id)
 and (p.department_id is null or c.department_id = p.department_id)
where p.role = 'student' and p.is_active
  and not exists (select 1 from public.student_enrollments e where e.student_id = p.id)
on conflict (student_id, course_id) do nothing;
