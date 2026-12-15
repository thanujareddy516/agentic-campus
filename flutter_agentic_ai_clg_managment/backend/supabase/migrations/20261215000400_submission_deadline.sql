-- Check receipt time on the server, including resubmissions from older clients.
create or replace function public.check_submission_deadline()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  deadline timestamptz;
begin
  if tg_op = 'UPDATE' and public.get_my_role() is distinct from 'student'
     and new.response is not distinct from old.response
     and new.file_path is not distinct from old.file_path
     and new.submitted_at is not distinct from old.submitted_at then
    return new; -- Grading does not change the submitted work.
  end if;

  select due_at into strict deadline from public.assignments where id = new.assignment_id;
  new.submitted_at := clock_timestamp();
  if new.submitted_at >= deadline then
    raise exception 'The submission deadline has passed.';
  end if;
  return new;
end;
$$;

create trigger check_submission_deadline
before insert or update on public.assignment_submissions
for each row execute function public.check_submission_deadline();
