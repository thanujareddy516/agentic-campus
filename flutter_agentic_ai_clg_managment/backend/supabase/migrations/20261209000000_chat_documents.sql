-- =====================================================================
-- UniSphere: documents uploaded into an AI chat.
--
-- Only the extracted TEXT is stored (not the original file), so the AI can
-- answer questions about it. Each document belongs to one chat and is
-- private to the person who uploaded it (even the Dean can't read it).
--
-- Run once: SQL Editor -> paste -> Run.
-- =====================================================================

create table public.chat_documents (
  id               uuid primary key default gen_random_uuid(),
  conversation_id  uuid not null references public.chat_conversations(id) on delete cascade,
  user_id          uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  filename         text not null check (length(filename) between 1 and 255),
  content_type     text,
  page_count       int,
  char_count       int not null,
  text_content     text not null,
  created_at       timestamptz not null default now()
);
create index idx_chat_documents_conv on public.chat_documents (conversation_id, created_at);

alter table public.chat_documents enable row level security;

create policy chat_documents_read on public.chat_documents for select to authenticated
  using (user_id = auth.uid());
create policy chat_documents_insert on public.chat_documents for insert to authenticated
  with check (user_id = auth.uid() and exists (
    select 1 from public.chat_conversations c
    where c.id = conversation_id and c.user_id = auth.uid()));
create policy chat_documents_delete on public.chat_documents for delete to authenticated
  using (user_id = auth.uid());

grant select, insert, delete on public.chat_documents to authenticated;
grant select, insert, update, delete on public.chat_documents to service_role;
