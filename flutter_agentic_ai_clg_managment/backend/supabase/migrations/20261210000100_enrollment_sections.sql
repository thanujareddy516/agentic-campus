-- A student can be in a different section for each course.
alter table public.student_enrollments
  add column if not exists section text;

create index if not exists student_enrollments_course_section
  on public.student_enrollments (course_id, section, student_id)
  where status = 'active';

comment on column public.student_enrollments.section is
  'The student section for this course enrollment, such as A or B.';
