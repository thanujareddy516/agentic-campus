-- Keep a rejected or deactivated account out of the pending sign-up queue.
alter table public.profiles
  add column if not exists approval_status text;

update public.profiles as p
set approval_status = case
  when p.is_active then 'approved'
  when u.banned_until > now() then 'deactivated'
  else 'pending'
end
from auth.users as u
where p.id = u.id and p.approval_status is null;

alter table public.profiles
  alter column approval_status set default 'approved',
  alter column approval_status set not null;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'profiles_approval_status_check'
      and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_approval_status_check
      check (approval_status in ('pending', 'approved', 'rejected', 'deactivated'));
  end if;
end;
$$;

-- New public sign-ups enter the admin queue. Dean-created accounts start active.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  dean_created boolean;
begin
  dean_created := coalesce(new.raw_app_meta_data ->> 'created_by', '') = 'dean';
  insert into public.profiles (id, email, full_name, is_active, approval_status)
  values (
    new.id, new.email,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), split_part(new.email, '@', 1)),
    dean_created,
    case when dean_created then 'approved' else 'pending' end
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

-- An account owner cannot approve or reject their own request via profile updates.
create or replace function public.protect_profile_fields()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if new.role            is distinct from old.role
    or new.is_active       is distinct from old.is_active
    or new.approval_status is distinct from old.approval_status
    or new.email           is distinct from old.email
    or new.department_id   is distinct from old.department_id
    or new.roll_number     is distinct from old.roll_number
    or new.employee_id     is distinct from old.employee_id
    or new.semester        is distinct from old.semester then
      raise exception 'Only an admin can change role, status, email, department or IDs';
    end if;
  end if;
  return new;
end;
$$;
