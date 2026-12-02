-- =====================================================================
-- 14_storage.sql  -  file uploads for the admin app
--
-- Two storage buckets:
--   public-media   images everybody may see: news cover images, the
--                  municipality logo. Public links; only the administrator
--                  can upload / replace / delete. Max 5 MB, images only.
--   private-files  municipal files: complaint attachments, documents,
--                  contracts, meeting minutes, decisions, supplier
--                  invoices, property documents. ONLY the active
--                  administrator can upload, see or delete them; the app
--                  opens them through short-lived signed links.
--                  Max 10 MB: images, PDF, Word, Excel.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires is_admin() (03). One transaction. Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if to_regclass('storage.buckets') is null or to_regclass('storage.objects') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Supabase Storage is not available.';
  end if;
  if to_regprocedure('public.is_admin()') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. public.is_admin() is missing.';
  end if;
end $$;


-- ---------------------------------------------------------------- buckets
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('public-media', 'public-media', true, 5242880,
   array['image/jpeg', 'image/png', 'image/webp', 'image/gif']),
  ('private-files', 'private-files', false, 10485760,
   array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'application/pdf',
         'application/msword',
         'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
         'application/vnd.ms-excel',
         'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'])
on conflict (id) do update
  set public             = excluded.public,
      file_size_limit    = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;


-- ---------------------------------------------------------------- access rules
-- public-media: files are served through their public link (no listing
-- rule needed); only the administrator writes.
drop policy if exists "Admin manages public media" on storage.objects;
create policy "Admin manages public media"
  on storage.objects for all to authenticated
  using (bucket_id = 'public-media' and public.is_admin())
  with check (bucket_id = 'public-media' and public.is_admin());

-- private-files: only the administrator, for everything.
drop policy if exists "Admin manages private files" on storage.objects;
create policy "Admin manages private files"
  on storage.objects for all to authenticated
  using (bucket_id = 'private-files' and public.is_admin())
  with check (bucket_id = 'private-files' and public.is_admin());

commit;
