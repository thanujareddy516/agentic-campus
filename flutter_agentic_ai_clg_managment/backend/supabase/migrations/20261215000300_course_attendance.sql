-- Session rows are private to staff. Only expose the caller's completed totals.
create or replace function public.my_course_attendance()
returns table(course_id uuid, attended bigint, total bigint)
language sql stable security definer set search_path = ''
as $$
  select s.course_id, count(*) filter (where r.status = 'present'), count(*)
  from public.attendance_records r
  join public.attendance_sessions s on s.id = r.session_id
  where r.student_id = auth.uid() and s.closed_at is not null
  group by s.course_id
$$;
revoke all on function public.my_course_attendance() from public, anon;
grant execute on function public.my_course_attendance() to authenticated;
