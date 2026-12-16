-- =====================================================================
-- UniSphere: extra sample data (run AFTER seed.sql). Safe to run again.
--
-- Fills in the accounts made from the app (akshay.a@atriauniversity.edu.in,
-- buradavenkata.r@atriauniversity.edu.in) and adds courses, classes, enrolments,
-- announcements, leave requests and messages so every screen has data.
-- Any of those two accounts that doesn't exist is simply skipped.
--
-- SQL Editor -> paste this file -> Run.
-- =====================================================================

do $$
declare
  v_teacher   uuid;   -- Prof. Nithya
  v_teacher2  uuid;   -- Prof. Rohith
  v_admin     uuid;   -- Dr. Anupama (Dean)
  v_s1        uuid;   -- Thanuja R
  v_s2        uuid;   -- Sanghavi S
  v_s3        uuid;   -- Akshay A
  v_cse       uuid := '00000000-0000-0000-0000-0000000000d1';
  v_mat       uuid := '00000000-0000-0000-0000-0000000000d2';
  v_cs301     uuid := '00000000-0000-0000-0000-0000000000c1';
  v_cs302     uuid := '00000000-0000-0000-0000-0000000000c2';
  v_cs303     uuid := '00000000-0000-0000-0000-0000000000c3';
  v_ma301     uuid := '00000000-0000-0000-0000-0000000000c4';
  v_cs304     uuid := '00000000-0000-0000-0000-0000000000c5';
  v_room204   uuid := '00000000-0000-0000-0000-0000000000a1';
  v_room105   uuid := '00000000-0000-0000-0000-0000000000a2';
  v_lab1      uuid := '00000000-0000-0000-0000-0000000000a3';
  v_os_teacher uuid;  -- teaches CS303 and MA301 (teacher2 if it exists, else Prof. Nithya)
begin
  select id into v_teacher  from auth.users where email = 'nithya.s@atriauniversity.edu.in';
  select id into v_teacher2 from auth.users where email = 'buradavenkata.r@atriauniversity.edu.in';
  select id into v_admin    from auth.users where email = 'anupama.s@atriauniversity.edu.in';
  select id into v_s1       from auth.users where email = 'thanuja.r@atriauniversity.edu.in';
  select id into v_s2       from auth.users where email = 'sanghavi.s@atriauniversity.edu.in';
  select id into v_s3       from auth.users where email = 'akshay.a@atriauniversity.edu.in';

  if v_teacher is null or v_s1 is null or v_s2 is null then
    raise exception 'Run seed.sql first (teacher@, student1@ and sanghavi.s@atriauniversity.edu.in must exist)';
  end if;
  v_os_teacher := coalesce(v_teacher2, v_teacher);

  -- Departments, courses, rooms --------------------------------------
  insert into public.departments (id, name, code) values
    (v_mat, 'Mathematics', 'MAT')
  on conflict (id) do nothing;

  insert into public.courses (id, code, name, department_id, credits, semester) values
    (v_cs303, 'CS303', 'Operating Systems',    v_cse, 4, 5),
    (v_ma301, 'MA301', 'Discrete Mathematics', v_mat, 3, 5),
    (v_cs304, 'CS304', 'Software Engineering', v_cse, 3, 5)
  on conflict (id) do nothing;

  insert into public.classrooms (id, name, building, capacity) values
    (v_room105, 'Room 105',       'Block A', 60),
    (v_lab1,    'Computer Lab 1', 'Block B', 40)
  on conflict (id) do nothing;

  -- The accounts made from the app get proper details ---------------
  if v_teacher2 is not null then
    update public.profiles
       set full_name = 'Prof. Rohith', role = 'teacher',
           employee_id = coalesce(employee_id, 'EMP-1002'), department_id = v_cse
     where id = v_teacher2;
  end if;
  if v_s3 is not null then
    update public.profiles
       set full_name = 'Akshay A', role = 'student',
           roll_number = coalesce(roll_number, 'CSE21003'), semester = 5, department_id = v_cse
     where id = v_s3;
  end if;

  -- Timetable (no clashes with seed.sql's CS301 / CS302) -------------
  --   CS301 Mon/Wed/Fri 10-11 and CS302 Tue/Thu 14-15 already exist.
  if not exists (select 1 from public.timetable_entries where course_id = v_cs303) then
    insert into public.timetable_entries (course_id, faculty_id, classroom_id, day_of_week, start_time, end_time) values
      (v_cs303, v_os_teacher, v_room105, 1, '11:30', '12:30'),
      (v_cs303, v_os_teacher, v_room105, 3, '14:00', '15:00');
  end if;
  if not exists (select 1 from public.timetable_entries where course_id = v_ma301) then
    insert into public.timetable_entries (course_id, faculty_id, classroom_id, day_of_week, start_time, end_time) values
      (v_ma301, v_os_teacher, v_room105, 2, '09:00', '10:00'),
      (v_ma301, v_os_teacher, v_room105, 4, '09:00', '10:00');
  end if;
  if not exists (select 1 from public.timetable_entries where course_id = v_cs304) then
    insert into public.timetable_entries (course_id, faculty_id, classroom_id, day_of_week, start_time, end_time) values
      (v_cs304, v_teacher, v_lab1, 4, '11:00', '12:00'),
      (v_cs304, v_teacher, v_lab1, 5, '14:00', '15:00');
  end if;

  -- Enrolments -------------------------------------------------------
  insert into public.student_enrollments (student_id, course_id) values
    (v_s1, v_cs303), (v_s1, v_ma301), (v_s1, v_cs304),
    (v_s2, v_cs303), (v_s2, v_ma301)
  on conflict (student_id, course_id) do nothing;
  if v_s3 is not null then
    insert into public.student_enrollments (student_id, course_id) values
      (v_s3, v_cs301), (v_s3, v_cs302), (v_s3, v_cs303), (v_s3, v_ma301)
    on conflict (student_id, course_id) do nothing;
  end if;

  -- Announcements ----------------------------------------------------
  if not exists (select 1 from public.announcements where title = 'OS Assignment 1') then
    insert into public.announcements (author_id, course_id, title, body)
    values (v_os_teacher, v_cs303, 'OS Assignment 1',
            'Assignment 1 on process scheduling is due next Friday. Submit it on the portal.');
  end if;
  if not exists (select 1 from public.announcements where title = 'MA301 tutorial moved') then
    insert into public.announcements (author_id, course_id, title, body)
    values (v_os_teacher, v_ma301, 'MA301 tutorial moved',
            'This week''s Discrete Mathematics tutorial moves to Thursday 9:00 in Room 105.');
  end if;
  if not exists (select 1 from public.announcements where title = 'Library hours extended') then
    insert into public.announcements (author_id, course_id, title, body)
    values (coalesce(v_admin, v_teacher), null, 'Library hours extended',
            'The central library stays open until 10 PM during the exam weeks.');
  end if;
  if not exists (select 1 from public.announcements where title = 'Software Engineering project teams') then
    insert into public.announcements (author_id, course_id, title, body)
    values (v_teacher, v_cs304, 'Software Engineering project teams',
            'Form teams of four and send your team list by Wednesday.');
  end if;

  -- Leave requests ---------------------------------------------------
  if v_s3 is not null and not exists (select 1 from public.leave_requests where student_id = v_s3) then
    insert into public.leave_requests (student_id, course_id, from_date, to_date, reason)
    values (v_s3, v_ma301, current_date + 3, current_date + 3, 'Medical check-up');
  end if;
  if not exists (select 1 from public.leave_requests where student_id = v_s1 and reason = 'Sports tournament') then
    insert into public.leave_requests (student_id, course_id, from_date, to_date, reason,
                                       status, reviewed_by, reviewed_at, review_note)
    values (v_s1, v_cs303, current_date + 6, current_date + 7, 'Sports tournament',
            'approved', v_os_teacher, now(), 'All the best for the tournament.');
  end if;

  -- Messages ---------------------------------------------------------
  if not exists (select 1 from public.messages where sender_id = v_s2 and recipient_id = v_teacher) then
    insert into public.messages (sender_id, recipient_id, body)
    values (v_s2, v_teacher, 'Can I submit my DBMS lab record on Monday?');
  end if;
  if v_s3 is not null and not exists (select 1 from public.messages where sender_id = v_os_teacher and recipient_id = v_s3) then
    insert into public.messages (sender_id, recipient_id, body)
    values (v_os_teacher, v_s3, 'Welcome to Operating Systems, Akshay. The slides are on the portal.');
  end if;
  if v_admin is not null and v_teacher2 is not null
     and not exists (select 1 from public.messages where sender_id = v_admin and recipient_id = v_teacher2) then
    insert into public.messages (sender_id, recipient_id, body)
    values (v_admin, v_teacher2, 'Please share the MA301 syllabus with the department by Friday.');
  end if;
  -- So every inbox and sent list has something.
  if not exists (select 1 from public.messages where sender_id = v_teacher and recipient_id = v_s2) then
    insert into public.messages (sender_id, recipient_id, body)
    values (v_teacher, v_s2, 'Yes Sanghavi, Monday is fine for the lab record.');
  end if;
  if not exists (select 1 from public.messages where sender_id = v_s1 and recipient_id = v_os_teacher) then
    insert into public.messages (sender_id, recipient_id, body)
    values (v_s1, v_os_teacher, 'Is Assignment 1 individual or in pairs?');
  end if;
  if v_s3 is not null and v_admin is not null
     and not exists (select 1 from public.messages where sender_id = v_s3 and recipient_id = v_admin) then
    insert into public.messages (sender_id, recipient_id, body)
    values (v_s3, v_admin, 'I would like to request a bonafide certificate for my internship.');
  end if;

  -- One rejected leave, so all three statuses appear.
  if not exists (select 1 from public.leave_requests where student_id = v_s2 and status = 'rejected') then
    insert into public.leave_requests (student_id, course_id, from_date, to_date, reason,
                                       status, reviewed_by, reviewed_at, review_note)
    values (v_s2, v_cs303, current_date + 9, current_date + 9, 'Cousin''s wedding',
            'rejected', v_os_teacher, now(), 'The OS lab test is on that day. Please attend.');
  end if;
end $$;
