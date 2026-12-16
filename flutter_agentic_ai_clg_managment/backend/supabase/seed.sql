-- =====================================================================
-- UniSphere: test data
--
-- BEFORE running: create these 3 users in the Supabase dashboard
--   Authentication -> Users -> Add user -> Create new user
--   (tick "Auto Confirm User"):
--     nithya.s@atriauniversity.edu.in
--     thanuja.r@atriauniversity.edu.in
--     sanghavi.s@atriauniversity.edu.in
--
-- Optional: anupama.s@atriauniversity.edu.in (the Dean). If it exists, it becomes admin.
--
-- Then: SQL Editor -> paste this file -> Run. Safe to run more than once.
--
-- Result: 1 teacher, 2 students, (1 Dean), 2 courses, a weekly timetable,
-- announcements, one pending leave request and one message.
-- =====================================================================

do $$
declare
  v_teacher  uuid;
  v_s1       uuid;
  v_s2       uuid;
  v_admin    uuid;
  v_dept     uuid := '00000000-0000-0000-0000-0000000000d1';
  v_c1       uuid := '00000000-0000-0000-0000-0000000000c1';
  v_c2       uuid := '00000000-0000-0000-0000-0000000000c2';
  v_room     uuid := '00000000-0000-0000-0000-0000000000a1';
begin
  select id into v_teacher from auth.users where email = 'nithya.s@atriauniversity.edu.in';
  select id into v_s1      from auth.users where email = 'thanuja.r@atriauniversity.edu.in';
  select id into v_s2      from auth.users where email = 'sanghavi.s@atriauniversity.edu.in';

  if v_teacher is null or v_s1 is null or v_s2 is null then
    raise exception 'Create teacher@, student1@ and sanghavi.s@atriauniversity.edu.in in Authentication -> Users first';
  end if;

  -- Reference data
  insert into public.departments (id, name, code)
  values (v_dept, 'Computer Science and Engineering', 'CSE')
  on conflict (id) do nothing;

  insert into public.courses (id, code, name, department_id, credits, semester) values
    (v_c1, 'CS301', 'Database Systems',  v_dept, 4, 5),
    (v_c2, 'CS302', 'Computer Networks', v_dept, 3, 5)
  on conflict (id) do nothing;

  insert into public.classrooms (id, name, building, capacity)
  values (v_room, 'Room 204', 'Block A', 60)
  on conflict (id) do nothing;

  -- Roles and details
  update public.profiles set role = 'teacher', full_name = 'Prof. Nithya',
         employee_id = 'EMP-1001', department_id = v_dept
   where id = v_teacher;
  update public.profiles set role = 'student', full_name = 'Thanuja R',
         roll_number = 'CSE21001', semester = 5, department_id = v_dept
   where id = v_s1;
  update public.profiles set role = 'student', full_name = 'Sanghavi S',
         roll_number = 'CSE21002', semester = 5, department_id = v_dept
   where id = v_s2;

  -- Timetable (only once)
  if not exists (select 1 from public.timetable_entries where faculty_id = v_teacher) then
    insert into public.timetable_entries (course_id, faculty_id, classroom_id, day_of_week, start_time, end_time) values
      (v_c1, v_teacher, v_room, 1, '10:00', '11:00'),
      (v_c1, v_teacher, v_room, 3, '10:00', '11:00'),
      (v_c1, v_teacher, v_room, 5, '10:00', '11:00'),
      (v_c2, v_teacher, v_room, 2, '14:00', '15:00'),
      (v_c2, v_teacher, v_room, 4, '14:00', '15:00');
  end if;

  -- Enrolments
  insert into public.student_enrollments (student_id, course_id) values
    (v_s1, v_c1), (v_s1, v_c2), (v_s2, v_c1), (v_s2, v_c2)
  on conflict (student_id, course_id) do nothing;

  -- Announcements (only once)
  if not exists (select 1 from public.announcements where author_id = v_teacher) then
    insert into public.announcements (author_id, course_id, title, body) values
      (v_teacher, null, 'Mid-semester exams',
       'Mid-semester exams start on the 15th. The timetable is on the notice board.'),
      (v_teacher, v_c1, 'CS301 lab moved',
       'This Friday''s Database Systems lab moves to Room 204.');
  end if;

  -- One pending leave request (only once)
  if not exists (select 1 from public.leave_requests where student_id = v_s2) then
    insert into public.leave_requests (student_id, course_id, from_date, to_date, reason)
    values (v_s2, v_c1, current_date + 1, current_date + 2, 'Family function');
  end if;

  -- One message from the teacher (only once)
  if not exists (select 1 from public.messages where sender_id = v_teacher) then
    insert into public.messages (sender_id, recipient_id, body)
    values (v_teacher, v_s1, 'Hi Thanuja, please submit your DBMS lab record by Friday.');
  end if;

  -- The Dean (optional user)
  select id into v_admin from auth.users where email = 'anupama.s@atriauniversity.edu.in';
  if v_admin is not null then
    update public.profiles set role = 'admin', full_name = 'Dr. Anupama',
           employee_id = 'EMP-0001', department_id = v_dept
     where id = v_admin;
  end if;
end $$;
