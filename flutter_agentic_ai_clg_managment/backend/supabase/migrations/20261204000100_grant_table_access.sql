-- =====================================================================
-- Let logged-in users reach the tables.
--
-- New Supabase projects do not grant table access automatically, so the
-- app and the AI agent got "permission denied for table ...".
-- Row-level security (in the init migration) still decides WHICH rows
-- each user can read or change; anonymous users get nothing.
--
-- Run once: SQL Editor -> paste -> Run.
-- =====================================================================

grant usage on schema public to authenticated;

grant select, insert, update, delete on
  public.departments,
  public.profiles,
  public.courses,
  public.classrooms,
  public.timetable_entries,
  public.student_enrollments,
  public.announcements,
  public.leave_requests
to authenticated;
