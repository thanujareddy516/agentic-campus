-- =====================================================================
-- UniSphere: teachers can add students to a course they teach.
--
-- 1. A teacher may enrol a student, but only in their OWN courses
--    (ones they have classes in, or created).
-- 2. To find the student, teachers can now see the list of active
--    students (before, only students already in their courses).
--
-- Changing sections stays with the Dean.
--
-- Run once, after 20261215000100_teacher_remove_students.sql.
-- =====================================================================

drop policy if exists enrollments_teacher_insert on public.student_enrollments;
create policy enrollments_teacher_insert on public.student_enrollments for insert to authenticated
  with check (public.is_course_teacher(course_id));

drop policy if exists profiles_teacher_sees_students on public.profiles;
create policy profiles_teacher_sees_students on public.profiles for select to authenticated
  using (role = 'student' and is_active and public.get_my_role() = 'teacher');
