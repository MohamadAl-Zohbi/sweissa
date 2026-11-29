-- 04_news_policies.sql
-- Access rules for the existing public.news table.
--   * Everyone (guests + logged-in users) can READ published news.
--   * Admins can read everything (drafts too) and insert / update / delete.
-- Safe to run more than once. Does not change or delete any news rows.
-- Requires public.is_admin() from 02_flexible_profiles.sql.

-- 1) ROW LEVEL SECURITY ------------------------------------------------------
alter table public.news enable row level security;

drop policy if exists "Anyone reads published news"  on public.news;
drop policy if exists "Admin reads all news"          on public.news;
drop policy if exists "Admin inserts news"            on public.news;
drop policy if exists "Admin updates news"            on public.news;
drop policy if exists "Admin deletes news"            on public.news;

create policy "Anyone reads published news"
  on public.news for select to anon, authenticated
  using (is_published = true);

create policy "Admin reads all news"
  on public.news for select to authenticated
  using (public.is_admin());

create policy "Admin inserts news"
  on public.news for insert to authenticated
  with check (public.is_admin());

create policy "Admin updates news"
  on public.news for update to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create policy "Admin deletes news"
  on public.news for delete to authenticated
  using (public.is_admin());

-- 2) TABLE PRIVILEGES ---------------------------------------------------------
-- Guests only need SELECT; RLS above still limits them to published rows.
grant select on public.news to anon, authenticated;
grant insert, update, delete on public.news to authenticated;

-- 3) INDEX for "latest published news" (home slider) --------------------------
create index if not exists news_published_at_idx
  on public.news (published_at desc)
  where is_published = true;
