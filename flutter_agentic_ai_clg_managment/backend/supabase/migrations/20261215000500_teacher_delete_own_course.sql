-- Timetable assignments alone do not grant deletion rights.
drop policy if exists courses_teacher_delete_own on public.courses;
create policy courses_teacher_delete_own on public.courses
  for delete to authenticated
  using (public.get_my_role() = 'teacher' and created_by = auth.uid());
