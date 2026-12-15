-- =====================================================================
-- UniSphere: teachers can remove a student from a course they teach.
--
-- Before, only the Dean could. A teacher can only remove students from
-- their OWN courses (ones they have classes in, or created). Enrolling
-- students and changing sections stay with the Dean.
--
-- Run once, after 20261215000000_teacher_courses.sql.
-- =====================================================================

drop policy if exists enrollments_teacher_delete on public.student_enrollments;
create policy enrollments_teacher_delete on public.student_enrollments for delete to authenticated
  using (public.is_course_teacher(course_id));
