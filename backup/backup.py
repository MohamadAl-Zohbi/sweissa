"""Full backup of the Sweissa system: database + uploaded files, encrypted.

Makes ONE file:  sweissa-backup-YYYY-MM-DD-HHMM.tar.gz.enc
Inside (after decrypting):
  roles.sql      database roles
  schema.sql     tables, functions, rules (public + private)
  data.sql       all rows, including logins (auth) and file records (storage)
  extras.sql     what the standard dump leaves out: our triggers on the
                 login table, the access rules on uploaded files, and the
                 scheduled jobs
  files/<bucket>/<path>   every uploaded file (logo, attachments, proofs...)
  manifest.json  when, row count of every table, size + checksum of every
                 file, who may do what on every table and function - used
                 by the restore check

Settings (environment variables - never write them in this file):
  BACKUP_DB_URL       database connection string (required)
  BACKUP_API_URL      e.g. https://<project>.supabase.co      (for files)
  BACKUP_SERVICE_KEY  service role / secret key                 (for files)
  BACKUP_PASSWORD     encryption password (required, 12+ characters)
  BACKUP_OUT          folder for the backup file (default: ./backups)
  SUPABASE_CLI        path to the supabase command (default: supabase)

Needs: python 3.10+, the supabase CLI, openssl, and psql (or docker).

Usage:  python backup.py            -> writes the encrypted backup
        python backup.py --keep-open -> also keeps the unencrypted folder
                                         (local testing only!)
"""

from __future__ import annotations

import datetime as dt
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.parse
import urllib.request

FORMAT_VERSION = 1


FAIL_PREFIX = "BACKUP FAILED"  # restore.py changes this to RESTORE FAILED


def die(msg: str) -> None:
    print(f"{FAIL_PREFIX}: {msg}", file=sys.stderr)
    sys.exit(1)


def env(name: str, required: bool = True, default: str | None = None) -> str:
    v = os.environ.get(name, default)
    if required and not v:
        die(f"{name} is not set")
    return v or ""


# ---------------------------------------------------------------- database


def psql_cmd(db_url: str) -> list[str]:
    """psql on PATH, otherwise psql inside the Supabase postgres image."""
    if shutil.which("psql"):
        return ["psql", db_url]
    url = db_url
    for local in ("@127.0.0.1:", "@localhost:"):
        url = url.replace(local, "@host.docker.internal:")
    image = os.environ.get("BACKUP_PSQL_IMAGE", "public.ecr.aws/supabase/postgres:17.12.0.002")
    return ["docker", "run", "--rm", "-i", image, "psql", url]


def sql(db_url: str, script: str) -> str:
    """Runs SQL, returns plain output (no headers, | between columns).
    Sent and read as raw bytes: text mode on Windows turns every line break
    into CRLF, so function code would come back changed."""
    r = subprocess.run(
        psql_cmd(db_url) + ["-X", "-q", "-t", "-A", "-F", "|", "-v", "ON_ERROR_STOP=1"],
        input=script.encode("utf-8"), capture_output=True,
    )
    if r.returncode != 0:
        die(f"psql: {r.stderr.decode('utf-8', 'replace').strip()[:500]}")
    return r.stdout.decode("utf-8")


def dump(cli: str, db_url: str, out: str, *flags: str) -> None:
    r = subprocess.run(
        [cli, "db", "dump", "--db-url", db_url, "-f", out, *flags],
        capture_output=True, text=True, encoding="utf-8",
    )
    if r.returncode != 0 or not os.path.exists(out):
        die(f"supabase db dump {' '.join(flags)}: {(r.stderr or r.stdout).strip()[-500:]}")


# what `supabase db dump` skips (auth / storage / cron are "managed" schemas)
EXTRAS_SQL = r"""
-- empty search path: every name comes out with its schema (public.x)
set search_path to pg_catalog;
select '-- Our triggers on the login (auth) and file (storage) tables';
select format('drop trigger if exists %I on %I.%I;', t.tgname, n.nspname, c.relname)
       || E'\n' || pg_get_triggerdef(t.oid) || ';'
from pg_trigger t
join pg_class c on c.oid = t.tgrelid
join pg_namespace n on n.oid = c.relnamespace
join pg_proc p on p.oid = t.tgfoid
join pg_namespace pn on pn.oid = p.pronamespace
where n.nspname in ('auth', 'storage') and not t.tgisinternal
  and pn.nspname not in ('auth', 'storage')
order by n.nspname, c.relname, t.tgname;

select '-- Access rules on uploaded files';
select format('drop policy if exists %I on %I.%I;', policyname, schemaname, tablename)
       || E'\n' || format('create policy %I on %I.%I as %s for %s to %s%s%s;',
            policyname, schemaname, tablename, permissive, cmd,
            array_to_string(roles, ', '),
            coalesce(' using (' || qual || ')', ''),
            coalesce(' with check (' || with_check || ')', ''))
from pg_policies where schemaname = 'storage'
order by tablename, policyname;

select '-- Scheduled jobs';
-- only when pg_cron is switched on (a project without it has no cron.job)
select to_regclass('cron.job') is not null as has_cron \gset
\if :has_cron
select format('select cron.unschedule(%L) where exists (select 1 from cron.job where jobname = %L);',
              jobname, jobname)
       || E'\n' || format('select cron.schedule(%L, %L, %L);', jobname, schedule, command)
from cron.job order by jobname;
\else
select '-- (none: pg_cron is not switched on)';
\endif
"""

# row count of every table we care about (the restore check compares these)
COUNTS_SQL = r"""
select format('select %L, count(*) from %I.%I', schemaname || '.' || tablename, schemaname, tablename)
from pg_tables
where schemaname in ('public', 'private')
   or (schemaname = 'auth' and tablename in ('users', 'identities'))
   or (schemaname = 'storage' and tablename in ('buckets', 'objects'))
   or (schemaname = 'cron' and tablename = 'job')
order by 1 \gexec
"""

# who may do what on every table, view, sequence and function of the app
# (sorted, so the restore check can compare them exactly). A new Supabase
# project gives new objects to everyone by default; the restore must end
# with exactly these permissions, not more.
PERMS_SQL = r"""
select k || '|' || (select string_agg(x, ',' order by x) from unnest(acl::text[]) x)
from (
  select 'table ' || c.relname as k, coalesce(c.relacl, acldefault('r', c.relowner)) as acl
  from pg_class c
  where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm', 'f')
  union all
  select 'sequence ' || c.relname, coalesce(c.relacl, acldefault('s', c.relowner))
  from pg_class c
  where c.relnamespace = 'public'::regnamespace and c.relkind = 'S'
  union all
  select 'function ' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')',
         coalesce(p.proacl, acldefault('f', p.proowner))
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace
) s
order by 1;
"""

VAULT_SQL = "select name from vault.secrets order by name;"


def read_permissions(db_url: str) -> dict[str, str]:
    """{'table news': 'anon=r/postgres,...', 'function is_admin()': ...}"""
    perms = {}
    for line in sql(db_url, PERMS_SQL).splitlines():
        if "|" in line:
            k, acl = line.rsplit("|", 1)
            perms[k] = acl
    return perms


# ------------------------------------------------------------------- files


def download_files(db_url: str, api: str, key: str, root: str) -> list[dict]:
    rows = sql(db_url, "select bucket_id, name from storage.objects order by 1, 2;")
    files = []
    for line in rows.splitlines():
        if not line.strip():
            continue
        bucket, name = line.split("|", 1)
        url = (f"{api.rstrip('/')}/storage/v1/object/"
               f"{urllib.parse.quote(bucket)}/{urllib.parse.quote(name, safe='/')}")
        req = urllib.request.Request(url, headers={"Authorization": f"Bearer {key}", "apikey": key})
        try:
            with urllib.request.urlopen(req, timeout=120) as r:
                data = r.read()
        except Exception as e:  # noqa: BLE001
            die(f"could not download file {bucket}/{name}: {e}")
        path = os.path.join(root, "files", bucket, *name.split("/"))
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(data)
        files.append({"bucket": bucket, "name": name, "size": len(data),
                      "sha256": hashlib.sha256(data).hexdigest()})
    return files


# -------------------------------------------------------------------- main


def main() -> None:
    keep_open = "--keep-open" in sys.argv
    db_url = env("BACKUP_DB_URL")
    password = env("BACKUP_PASSWORD")
    if len(password) < 12:
        die("BACKUP_PASSWORD must be at least 12 characters")
    api = env("BACKUP_API_URL", required=False)
    key = env("BACKUP_SERVICE_KEY", required=False)
    if bool(api) != bool(key):
        die("set both BACKUP_API_URL and BACKUP_SERVICE_KEY (or neither)")
    cli = env("SUPABASE_CLI", required=False, default="supabase")
    out_dir = os.path.abspath(env("BACKUP_OUT", required=False, default="backups"))
    if not shutil.which("openssl"):
        die("openssl not found")

    now = dt.datetime.now(dt.timezone.utc)
    name = f"sweissa-backup-{now:%Y-%m-%d-%H%M}"
    work = tempfile.mkdtemp(prefix="sweissa-backup-")
    root = os.path.join(work, name)
    os.makedirs(root)
    try:
        print("1/5 database: roles, structure, data ...")
        dump(cli, db_url, os.path.join(root, "roles.sql"), "--role-only")
        dump(cli, db_url, os.path.join(root, "schema.sql"))
        dump(cli, db_url, os.path.join(root, "data.sql"), "--use-copy", "--data-only")

        print("2/5 extras: login triggers, file rules, scheduled jobs ...")
        extras = sql(db_url, EXTRAS_SQL)
        vault = [v for v in sql(db_url, VAULT_SQL).splitlines() if v.strip()]
        with open(os.path.join(root, "extras.sql"), "w", encoding="utf-8", newline="") as f:
            f.write("-- Run AFTER schema.sql and data.sql.\n")
            if vault:
                f.write("-- Vault secrets (values are NOT copied - enter them again by hand): "
                        + ", ".join(vault) + "\n")
            f.write(extras)

        print("3/5 row counts + permissions ...")
        counts = {}
        for line in sql(db_url, COUNTS_SQL).splitlines():
            if "|" in line:
                t, n = line.rsplit("|", 1)
                counts[t] = int(n)
        permissions = read_permissions(db_url)

        files: list[dict] = []
        if api:
            print("4/5 uploaded files ...")
            files = download_files(db_url, api, key, root)
        else:
            print("4/5 uploaded files: SKIPPED (BACKUP_API_URL not set)")

        manifest = {
            "format": FORMAT_VERSION,
            "created_at": now.isoformat(timespec="seconds"),
            "tables": counts,
            "files": files,
            "files_skipped": not api,
            "vault_secret_names": vault,
            "permissions": permissions,
        }
        with open(os.path.join(root, "manifest.json"), "w", encoding="utf-8") as f:
            json.dump(manifest, f, indent=2, ensure_ascii=False)

        print("5/5 pack + encrypt ...")
        os.makedirs(out_dir, exist_ok=True)
        tar_path = os.path.join(work, name + ".tar.gz")
        with tarfile.open(tar_path, "w:gz") as tar:
            tar.add(root, arcname=name)
        enc_path = os.path.join(out_dir, name + ".tar.gz.enc")
        r = subprocess.run(
            ["openssl", "enc", "-aes-256-cbc", "-pbkdf2", "-iter", "600000", "-salt",
             "-in", tar_path, "-out", enc_path, "-pass", "env:BACKUP_PASSWORD"],
            capture_output=True, text=True,
        )
        if r.returncode != 0:
            die(f"openssl: {r.stderr.strip()}")
        with open(enc_path, "rb") as f:
            digest = hashlib.sha256(f.read()).hexdigest()
        with open(enc_path + ".sha256", "w", newline="\n") as f:
            f.write(f"{digest}  {os.path.basename(enc_path)}\n")

        if keep_open:
            shutil.copytree(root, os.path.join(out_dir, name), dirs_exist_ok=True)

        total = sum(counts.values())
        size = os.path.getsize(enc_path)
        print(f"OK  {enc_path}")
        print(f"    {len(counts)} tables, {total} rows, {len(files)} files, "
              f"{size / 1024 / 1024:.1f} MB encrypted")
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main()
