-- No student identifier is sent over Bluetooth. Only hashes of random tokens
-- are stored; tokens expire after five minutes and are consumed on check-in.
alter table public.attendance_records
  add column if not exists beacon_hash bytea,
  add column if not exists beacon_expires_at timestamptz;

create unique index if not exists attendance_records_beacon_hash
  on public.attendance_records(beacon_hash) where beacon_hash is not null;

create or replace function public.issue_attendance_beacon()
returns table(session_id uuid, token text, course_name text)
language plpgsql security definer set search_path = ''
as $$
declare
  v_session uuid;
  v_name text;
  v_token text;
begin
  if auth.uid() is null then raise exception 'Sign in first'; end if;
  select s.id, c.name into v_session, v_name
  from public.attendance_records r
  join public.attendance_sessions s on s.id = r.session_id
  join public.courses c on c.id = s.course_id
  join public.student_enrollments e
    on e.course_id = s.course_id and e.student_id = r.student_id and e.status = 'active'
  where r.student_id = auth.uid() and s.closed_at is null
    and s.opened_at > now() - interval '4 hours'
  order by s.opened_at desc limit 1;
  if v_session is null then return; end if;

  -- 24 hexadecimal characters fit in the existing 12-byte BLE UUID payload.
  -- gen_random_uuid uses the database cryptographic random generator.
  v_token := left(replace(pg_catalog.gen_random_uuid()::text, '-', ''), 24);
  update public.attendance_records r
    set beacon_hash = pg_catalog.sha256(pg_catalog.decode(v_token, 'hex')),
        beacon_expires_at = now() + interval '5 minutes'
    where r.session_id = v_session and r.student_id = auth.uid()
      and r.status = 'absent';
  if not found then return; end if;
  return query select v_session, v_token, v_name;
end;
$$;

create or replace function public.confirm_attendance_beacon(
  p_session_id uuid, p_token text
)
returns text
language plpgsql security definer set search_path = ''
as $$
declare v_roll text;
begin
  if auth.uid() is null or p_token !~ '^[0-9a-fA-F]{24}$' then
    raise exception 'Invalid attendance token';
  end if;
  update public.attendance_records r
    set status = 'present', checked_in_at = now(),
        beacon_hash = null, beacon_expires_at = null
  from public.attendance_sessions s, public.profiles p,
       public.student_enrollments e
  where s.id = p_session_id and s.id = r.session_id
    and s.closed_at is null and s.opened_at > now() - interval '4 hours'
    and s.teacher_id = auth.uid()
    and p.id = r.student_id
    and e.course_id = s.course_id and e.student_id = r.student_id
    and e.status = 'active'
    and r.status = 'absent'
    and r.beacon_expires_at > now()
    and r.beacon_hash = pg_catalog.sha256(pg_catalog.decode(lower(p_token), 'hex'))
  returning p.roll_number into v_roll;
  if v_roll is null then raise exception 'Token expired, already used, or not enrolled'; end if;
  return v_roll;
end;
$$;

revoke all on function public.issue_attendance_beacon() from public, anon;
revoke all on function public.confirm_attendance_beacon(uuid, text) from public, anon;
grant execute on function public.issue_attendance_beacon() to authenticated;
grant execute on function public.confirm_attendance_beacon(uuid, text) to authenticated;
