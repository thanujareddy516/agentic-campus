-- =====================================================================
-- UniSphere: teachers can create courses too (before, only the Dean).
--
-- A course remembers who created it (created_by). A teacher who creates
-- a course counts as its teacher straight away, so they can add its
-- classes to the timetable, post assignments and upload materials,
-- even before the course has any timetable entry.
--
-- Teachers can only ADD courses. Changing or deleting a course, and
-- enrolling students, stay with the Dean.
--
-- Run once: SQL Editor -> paste -> Run.
-- =====================================================================

alter table public.courses
  add column if not exists created_by uuid default auth.uid()
    references public.profiles(id) on delete set null;

-- Teachers may add a course, and it must be recorded as theirs.
drop policy if exists courses_teacher_insert on public.courses;
create policy courses_teacher_insert on public.courses for insert to authenticated
  with check (public.get_my_role() = 'teacher' and created_by = auth.uid());

-- "Does the logged-in teacher teach this course?" now also says yes for a
-- course they created.
create or replace function public.is_course_teacher(p_course_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.get_my_role() = 'teacher' and (
    exists (select 1 from public.timetable_entries
            where course_id = p_course_id and faculty_id = auth.uid())
    or exists (select 1 from public.courses
               where id = p_course_id and created_by = auth.uid())
  );
$$;
