-- Stardify board: run once in Supabase > SQL Editor > New query

-- 1) Posts table (stores title, file info and a masked author name)
create table if not exists public.posts (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  author      text not null default regexp_replace(coalesce(auth.jwt()->>'email',''), '^(.{1,2}).*(@.*)$', '\1***\2'),
  title       text not null check (char_length(title) between 1 and 100),
  file_path   text not null,
  file_name   text not null,
  file_size   bigint not null check (file_size > 0 and file_size <= 10485760),
  created_at  timestamptz not null default now()
);

alter table public.posts enable row level security;

-- Signed-in members can read every post
create policy "members read posts"
  on public.posts for select to authenticated
  using (true);

-- Members can only add posts under their own account
create policy "members add own posts"
  on public.posts for insert to authenticated
  with check (user_id = auth.uid());

-- Members can only delete their own posts
create policy "members delete own posts"
  on public.posts for delete to authenticated
  using (user_id = auth.uid());

-- 2) Private storage bucket (10 MB per file)
insert into storage.buckets (id, name, public, file_size_limit)
values ('board-files', 'board-files', false, 10485760)
on conflict (id) do update set public = false, file_size_limit = 10485760;

-- Signed-in members can download files (through short-lived signed links)
create policy "members read board files"
  on storage.objects for select to authenticated
  using (bucket_id = 'board-files');

-- Members can upload only into their own folder, and only allowed file types
create policy "members upload own board files"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'board-files'
    and (storage.foldername(name))[1] = auth.uid()::text
    and lower(storage.extension(name)) in
      ('pdf','png','jpg','jpeg','gif','webp','doc','docx','xls','xlsx','ppt','pptx','txt','csv','zip','hwp','hwpx')
  );

-- Members can delete only their own files
create policy "members delete own board files"
  on storage.objects for delete to authenticated
  using (bucket_id = 'board-files' and (storage.foldername(name))[1] = auth.uid()::text);
