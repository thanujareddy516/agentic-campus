-- Only Atria University emails (@atriauniversity.edu.in) can have an account.
--
-- Checked inside the database, so it applies to every way an account is made
-- or changed: public sign-up in the app, the Dean's Manage Accounts screen,
-- and the Supabase dashboard. The app and backend show a friendly message
-- first; this is the rule that cannot be skipped.

create or replace function public.require_atria_email()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.email is null or lower(new.email) not like '%@atriauniversity.edu.in' then
    raise exception 'Only Atria University emails (@atriauniversity.edu.in) can use Univerze';
  end if;
  return new;
end;
$$;

drop trigger if exists require_atria_email on auth.users;
create trigger require_atria_email
  before insert or update of email on auth.users
  for each row execute function public.require_atria_email();
