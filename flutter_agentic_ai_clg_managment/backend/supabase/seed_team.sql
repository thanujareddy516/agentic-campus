-- =====================================================================
-- UniSphere: the full team (run AFTER seed.sql and seed_more.sql).
-- Safe to run again. Any account below that doesn't exist yet is skipped,
-- so you can run it now and again after creating the missing logins.
--
--   Dean:     Dr. Anupama        anupama.s@atriauniversity.edu.in
--   Faculty:  Prof. Nithya       nithya.s@atriauniversity.edu.in     CS301, CS302
--             Prof. Rohith       buradavenkata.r@atriauniversity.edu.in     CS303, MA301
--             Prof. Varsha       teacher3@unisphere.test    CS304
--             Prof. Gourish      teacher4@unisphere.test    CS305
--             Prof. Vibha        teacher5@unisphere.test    HS301
--   Students: Thanuja R          thanuja.r@atriauniversity.edu.in    CSE21001
--             Sanghavi S         sanghavi.s@atriauniversity.edu.in    CSE21002
--             Akshay A           akshay.a@atriauniversity.edu.in     CSE21003
--             Jashan S           jashan.s@atriauniversity.edu.in    CSE21004
--
-- Create a missing login first: Authentication -> Users -> Add user ->
-- Create new user (tick Auto Confirm User). Then SQL Editor -> paste -> Run.
-- =====================================================================

do $$
declare
  v_nithya   uuid;
  v_rohith   uuid;
  v_varsha   uuid;
  v_gourish  uuid;
  v_vibha    uuid;
  v_anupama  uuid;
  v_thanuja  uuid;
  v_sanghavi uuid;
  v_akshay   uuid;
  v_jashan   uuid;
  v_cse      uuid := '00000000-0000-0000-0000-0000000000d1';
  v_hum      uuid := '00000000-0000-0000-0000-0000000000d3';
  v_cs301    uuid := '00000000-0000-0000-0000-0000000000c1';
  v_cs302    uuid := '00000000-0000-0000-0000-0000000000c2';
  v_cs303    uuid := '00000000-0000-0000-0000-0000000000c3';
  v_ma301    uuid := '00000000-0000-0000-0000-0000000000c4';
  v_cs304    uuid := '00000000-0000-0000-0000-0000000000c5';
  v_cs305    uuid := '00000000-0000-0000-0000-0000000000c6';
  v_hs301    uuid := '00000000-0000-0000-0000-0000000000c7';
  v_room204  uuid := '00000000-0000-0000-0000-0000000000a1';
  v_lab1     uuid := '00000000-0000-0000-0000-0000000000a3';
begin
  select id into v_nithya   from auth.users where email = 'nithya.s@atriauniversity.edu.in';
  select id into v_rohith   from auth.users where email = 'buradavenkata.r@atriauniversity.edu.in';
  select id into v_varsha   from auth.users where email = 'teacher3@unisphere.test';
  select id into v_gourish  from auth.users where email = 'teacher4@unisphere.test';
  select id into v_vibha    from auth.users where email = 'teacher5@unisphere.test';
  select id into v_anupama  from auth.users where email = 'anupama.s@atriauniversity.edu.in';
  select id into v_thanuja  from auth.users where email = 'thanuja.r@atriauniversity.edu.in';
  select id into v_sanghavi from auth.users where email = 'sanghavi.s@atriauniversity.edu.in';
  select id into v_akshay   from auth.users where email = 'akshay.a@atriauniversity.edu.in';
  select id into v_jashan   from auth.users where email = 'jashan.s@atriauniversity.edu.in';

  if v_nithya is null or v_thanuja is null or v_sanghavi is null then
    raise exception 'Run seed.sql and seed_more.sql first';
  end if;

  -- New department and courses (before anyone is placed in them) -----
  insert into public.departments (id, name, code) values (v_hum, 'Humanities', 'HUM')
  on conflict (id) do nothing;
  insert into public.courses (id, code, name, department_id, credits, semester) values
    (v_cs305, 'CS305', 'Machine Learning',            v_cse, 4, 5),
    (v_hs301, 'HS301', 'Professional Communication',  v_hum, 2, 5)
  on conflict (id) do nothing;

  -- Names, roles and ID numbers (each only if the login exists) ------
  update public.profiles set full_name = 'Dr. Anupama', role = 'admin', employee_id = 'EMP-0001', department_id = v_cse where id = v_anupama;
  update public.profiles set full_name = 'Prof. Nithya',  role = 'teacher', employee_id = 'EMP-1001', department_id = v_cse where id = v_nithya;
  update public.profiles set full_name = 'Prof. Rohith',  role = 'teacher', employee_id = 'EMP-1002', department_id = v_cse where id = v_rohith;
  update public.profiles set full_name = 'Prof. Varsha',  role = 'teacher', employee_id = 'EMP-1003', department_id = v_cse where id = v_varsha;
  update public.profiles set full_name = 'Prof. Gourish', role = 'teacher', employee_id = 'EMP-1004', department_id = v_cse where id = v_gourish;
  update public.profiles set full_name = 'Prof. Vibha',   role = 'teacher', employee_id = 'EMP-1005', department_id = v_hum where id = v_vibha;
  update public.profiles set full_name = 'Thanuja R',  role = 'student', roll_number = 'CSE21001', semester = 5, department_id = v_cse where id = v_thanuja;
  update public.profiles set full_name = 'Sanghavi S', role = 'student', roll_number = 'CSE21002', semester = 5, department_id = v_cse where id = v_sanghavi;
  update public.profiles set full_name = 'Akshay A',   role = 'student', roll_number = 'CSE21003', semester = 5, department_id = v_cse where id = v_akshay;
  update public.profiles set full_name = 'Jashan S',   role = 'student', roll_number = 'CSE21004', semester = 5, department_id = v_cse where id = v_jashan;

  -- CS304 Software Engineering moves to Prof. Varsha -----------------
  if v_varsha is not null then
    update public.timetable_entries set faculty_id = v_varsha where course_id = v_cs304;
    update public.announcements set author_id = v_varsha
     where title = 'Software Engineering project teams' and author_id = v_nithya;
  end if;

  -- New classes (no clashes with any existing class or room) ---------
  if v_gourish is not null and not exists (select 1 from public.timetable_entries where course_id = v_cs305) then
    insert into public.timetable_entries (course_id, faculty_id, classroom_id, day_of_week, start_time, end_time) values
      (v_cs305, v_gourish, v_lab1, 2, '11:00', '12:00'),
      (v_cs305, v_gourish, v_lab1, 5, '11:30', '12:30');
  end if;
  if v_vibha is not null and not exists (select 1 from public.timetable_entries where course_id = v_hs301) then
    insert into public.timetable_entries (course_id, faculty_id, classroom_id, day_of_week, start_time, end_time) values
      (v_hs301, v_vibha, v_room204, 1, '14:00', '15:00'),
      (v_hs301, v_vibha, v_room204, 3, '11:30', '12:30');
  end if;

  -- Enrolments (only in courses that have a teacher) -----------------
  insert into public.student_enrollments (student_id, course_id)
  select s.id, c.id
  from (values (v_thanuja), (v_sanghavi), (v_akshay), (v_jashan)) as s(id)
  cross join (values (v_cs301), (v_cs302), (v_cs303), (v_ma301), (v_cs304), (v_cs305), (v_hs301)) as c(id)
  where s.id is not null
    and exists (select 1 from public.timetable_entries t where t.course_id = c.id)
  on conflict (student_id, course_id) do nothing;

  -- A little content from the new people -----------------------------
  if v_gourish is not null and not exists (select 1 from public.announcements where title = 'ML lab: install Python') then
    insert into public.announcements (author_id, course_id, title, body)
    values (v_gourish, v_cs305, 'ML lab: install Python',
            'Please install Python 3.12 and Jupyter before Tuesday''s Machine Learning lab.');
  end if;
  if v_vibha is not null and not exists (select 1 from public.announcements where title = 'Presentation topics') then
    insert into public.announcements (author_id, course_id, title, body)
    values (v_vibha, v_hs301, 'Presentation topics',
            'Choose a topic for your 5-minute presentation and send it to me by Friday.');
  end if;
  if v_jashan is not null and not exists (select 1 from public.leave_requests where student_id = v_jashan) then
    insert into public.leave_requests (student_id, course_id, from_date, to_date, reason)
    values (v_jashan, v_cs302, current_date + 4, current_date + 4, 'Hackathon at another college');
  end if;
  if v_jashan is not null and v_gourish is not null
     and not exists (select 1 from public.messages where sender_id = v_jashan and recipient_id = v_gourish) then
    insert into public.messages (sender_id, recipient_id, body)
    values (v_jashan, v_gourish, 'Can we use scikit-learn for the ML mini project?');
  end if;
end $$;
