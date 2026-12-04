-- =====================================================================
-- UniSphere: AI chat history, AI actions (confirm / cancel), messaging,
-- and leave request validation.
--
-- Messaging is adapted from AttendEase (teacher <-> student messages).
-- Run once after the earlier migrations: SQL Editor -> paste -> Run.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Leave request checks (dates, length, enrolment, overlap)
-- ---------------------------------------------------------------------

create or replace function public.validate_leave_request()
returns trigger language plpgsql set search_path = public as $$
declare
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
begin
  if new.from_date < v_today then
    raise exception 'Leave cannot start in the past';
  end if;
  if new.to_date - new.from_date > 30 then
    raise exception 'Leave cannot be longer than 31 days';
  end if;
  if length(trim(new.reason)) < 3 then
    raise exception 'Please give a reason for the leave';
  end if;
  if new.course_id is not null and not exists (
       select 1 from public.student_enrollments
       where student_id = new.student_id and course_id = new.course_id and status = 'active') then
    raise exception 'You are not enrolled in that course';
  end if;
  if exists (
       select 1 from public.leave_requests l
       where l.student_id = new.student_id
         and l.status in ('pending', 'approved')
         and l.from_date <= new.to_date and l.to_date >= new.from_date
         and (l.course_id is null or new.course_id is null or l.course_id = new.course_id)) then
    raise exception 'You already have a leave request for those dates';
  end if;
  return new;
end;
$$;

create trigger validate_leave_request
  before insert on public.leave_requests
  for each row execute function public.validate_leave_request();


-- ---------------------------------------------------------------------
-- 2. Messaging (from AttendEase)
-- ---------------------------------------------------------------------

create table public.messages (
  id            uuid primary key default gen_random_uuid(),
  sender_id     uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  recipient_id  uuid not null references public.profiles(id) on delete cascade,
  body          text not null check (length(trim(body)) between 1 and 2000),
  read_at       timestamptz,
  created_at    timestamptz not null default now(),
  check (sender_id <> recipient_id)
);
create index idx_messages_recipient on public.messages (recipient_id, created_at desc);
create index idx_messages_sender    on public.messages (sender_id, created_at desc);

-- Who may the logged-in user message?
--   student -> their own teachers, and the Dean (admin)
--   teacher -> their own students, other teachers, the Dean
--   admin   -> anyone active
create or replace function public.can_message(p_recipient uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select case public.get_my_role()
    when 'admin' then exists (
      select 1 from public.profiles where id = p_recipient and is_active)
    when 'teacher' then public.teaches_student(p_recipient) or exists (
      select 1 from public.profiles
      where id = p_recipient and is_active and role in ('teacher', 'admin'))
    when 'student' then exists (
      select 1 from public.profiles where id = p_recipient and is_active and role = 'admin')
      or exists (
      select 1
      from public.student_enrollments se
      join public.timetable_entries te on te.course_id = se.course_id
      where se.student_id = auth.uid() and se.status = 'active' and te.faculty_id = p_recipient)
    else false
  end;
$$;

-- Mark received messages as read (all, or only the given ids).
create or replace function public.mark_messages_read(p_ids uuid[] default null)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_count int;
begin
  update public.messages
     set read_at = now()
   where recipient_id = auth.uid()
     and read_at is null
     and (p_ids is null or id = any (p_ids));
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

alter table public.messages enable row level security;

create policy messages_read on public.messages for select to authenticated
  using (sender_id = auth.uid() or recipient_id = auth.uid());
create policy messages_send on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and read_at is null and public.can_message(recipient_id));


-- ---------------------------------------------------------------------
-- 3. AI chat history
-- ---------------------------------------------------------------------

create table public.chat_conversations (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  title       text not null default 'New chat',
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index idx_conversations_user on public.chat_conversations (user_id, updated_at desc);

create table public.chat_messages (
  id               uuid primary key default gen_random_uuid(),
  conversation_id  uuid not null references public.chat_conversations(id) on delete cascade,
  user_id          uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  role             text not null check (role in ('user', 'assistant')),
  content          text not null,
  metadata         jsonb not null default '{}'::jsonb,  -- tools used, pending action id, ...
  created_at       timestamptz not null default now()
);
create index idx_chat_messages_conv on public.chat_messages (conversation_id, created_at);
create index idx_chat_messages_user on public.chat_messages (user_id, created_at);

alter table public.chat_conversations enable row level security;
alter table public.chat_messages      enable row level security;

create policy conversations_own on public.chat_conversations for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy chat_messages_read on public.chat_messages for select to authenticated
  using (user_id = auth.uid());
create policy chat_messages_insert on public.chat_messages for insert to authenticated
  with check (user_id = auth.uid() and exists (
    select 1 from public.chat_conversations c
    where c.id = conversation_id and c.user_id = auth.uid()));
create policy chat_messages_delete on public.chat_messages for delete to authenticated
  using (user_id = auth.uid());


-- ---------------------------------------------------------------------
-- 4. AI actions: every change the AI proposes, and whether the user
--    confirmed it. Written only by the Python backend (secret key),
--    so users cannot fake or edit this log.
-- ---------------------------------------------------------------------

create table public.ai_actions (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null references public.profiles(id) on delete cascade,
  conversation_id  uuid references public.chat_conversations(id) on delete set null,
  tool             text not null,
  args             jsonb not null default '{}'::jsonb,
  summary          text not null,
  status           text not null default 'pending'
                   check (status in ('pending', 'confirmed', 'cancelled', 'expired', 'failed')),
  result           jsonb,
  created_at       timestamptz not null default now(),
  expires_at       timestamptz not null default now() + interval '10 minutes',
  decided_at       timestamptz
);
create index idx_ai_actions_user on public.ai_actions (user_id, created_at desc);
create index idx_ai_actions_conv on public.ai_actions (conversation_id) where status = 'pending';

alter table public.ai_actions enable row level security;

create policy ai_actions_read on public.ai_actions for select to authenticated
  using (user_id = auth.uid() or public.is_admin());


-- ---------------------------------------------------------------------
-- 5. Access for logged-in users (row-level security still applies)
-- ---------------------------------------------------------------------

grant select, insert on public.messages to authenticated;
grant select, insert, update, delete on public.chat_conversations to authenticated;
grant select, insert, delete on public.chat_messages to authenticated;
grant select on public.ai_actions to authenticated;

-- The backend server's role (writes ai_actions, creates users).
-- Never exposed to the app.
grant usage on schema public to service_role;
grant select, insert, update, delete on all tables in schema public to service_role;

revoke execute on function public.can_message(uuid), public.mark_messages_read(uuid[])
  from public, anon;
grant execute on function public.can_message(uuid), public.mark_messages_read(uuid[])
  to authenticated;
revoke execute on function public.validate_leave_request() from public, anon, authenticated;

-- Live updates for new messages in the app.
alter publication supabase_realtime add table public.messages;
