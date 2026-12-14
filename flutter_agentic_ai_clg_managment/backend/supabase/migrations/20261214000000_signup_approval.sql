-- Public sign-up with Dean approval.
--
-- Anyone can sign up from the app, but the new account starts INACTIVE.
-- The Dean approves it in Manage Accounts (set_active). Until then the
-- account can sign in but sees nothing and cannot use the AI.
--
-- Accounts the Dean creates (backend admin_users.create_user) carry
-- app_metadata.created_by = 'dean' and start active. app_metadata can only be
-- set with the server's secret key, so a stranger cannot fake it.

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, full_name, is_active)
  values (new.id, new.email,
          coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), split_part(new.email, '@', 1)),
          coalesce(new.raw_app_meta_data ->> 'created_by', '') = 'dean')
  on conflict (id) do nothing;
  return new;
end;
$$;

-- Shared campus lists were readable by ANY signed-in account. Now only active
-- (approved) accounts can read them. get_my_role() is null for inactive users.
drop policy if exists departments_read on public.departments;
create policy departments_read on public.departments for select to authenticated
  using (public.get_my_role() is not null);

drop policy if exists courses_read on public.courses;
create policy courses_read on public.courses for select to authenticated
  using (public.get_my_role() is not null);

drop policy if exists classrooms_read on public.classrooms;
create policy classrooms_read on public.classrooms for select to authenticated
  using (public.get_my_role() is not null);

drop policy if exists timetable_read on public.timetable_entries;
create policy timetable_read on public.timetable_entries for select to authenticated
  using (public.get_my_role() is not null);

-- General announcements (no course): approved accounts only.
drop policy if exists announcements_read on public.announcements;
create policy announcements_read on public.announcements for select to authenticated
  using ((course_id is null and public.get_my_role() is not null)
         or public.is_enrolled(course_id) or public.is_course_teacher(course_id)
         or author_id = auth.uid() or public.is_admin());

-- Teachers' and the Dean's profiles: visible to approved accounts only.
-- Everyone can still read their own profile (the app needs it to show
-- "waiting for approval").
drop policy if exists profiles_read on public.profiles;
create policy profiles_read on public.profiles for select to authenticated
  using (id = auth.uid()
         or (role in ('teacher', 'admin') and public.get_my_role() is not null)
         or public.teaches_student(id) or public.is_admin());
