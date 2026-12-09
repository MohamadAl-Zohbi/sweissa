"""Puts a Sweissa backup (made by backup.py) back into an EMPTY Supabase project.

Steps: check the file's fingerprint -> decrypt -> load roles, structure,
exact permissions, data and extras in ONE transaction (all or nothing) ->
upload the files -> compare every table's row count, every file's checksum
and the permissions of every table and function with the backup's list.

It refuses to touch a database that already has our tables, so it can never
overwrite a working system. To restore after a disaster: create a new
Supabase project, then run this against it (see BACKUP.md).

Settings (environment variables):
  BACKUP_PASSWORD      the encryption password used for the backup
  RESTORE_DB_URL       connection string of the EMPTY target database
  RESTORE_API_URL      e.g. https://<new-project>.supabase.co   (for files)
  RESTORE_SERVICE_KEY  its service role / secret key             (for files)

Usage:
  python restore.py <backup.tar.gz.enc>               restore + verify
  python restore.py <backup.tar.gz.enc> --check-only  only decrypt and check
                                                      the file (no database)
  python restore.py <backup.tar.gz.enc> --verify-only compare a restored
                                                      system with the backup
"""

from __future__ import annotations

import hashlib
import json
import mimetypes
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import backup  # noqa: E402
from backup import COUNTS_SQL, FORMAT_VERSION, env, read_permissions, sql  # noqa: E402

backup.FAIL_PREFIX = "RESTORE FAILED"


def die(msg: str) -> None:
    print(f"RESTORE FAILED: {msg}", file=sys.stderr)
    sys.exit(1)


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def open_backup(path: str, work: str) -> str:
    """Checks + decrypts + unpacks. Returns the folder with the backup."""
    side = path + ".sha256"
    if os.path.exists(side):
        expected = open(side, encoding="utf-8").read().split()[0]
        if sha256_file(path) != expected:
            die("the backup file is damaged (fingerprint does not match)")
        print("    fingerprint OK")
    tar_path = os.path.join(work, "backup.tar.gz")
    r = subprocess.run(
        ["openssl", "enc", "-d", "-aes-256-cbc", "-pbkdf2", "-iter", "600000",
         "-in", path, "-out", tar_path, "-pass", "env:BACKUP_PASSWORD"],
        capture_output=True, text=True,
    )
    if r.returncode != 0:
        die("could not decrypt - wrong BACKUP_PASSWORD or damaged file")
    with tarfile.open(tar_path, "r:gz") as tar:
        tar.extractall(work, filter="data")  # "data": no paths outside work
    os.remove(tar_path)
    dirs = [d for d in os.listdir(work) if d.startswith("sweissa-backup-")]
    if len(dirs) != 1:
        die("unexpected backup contents")
    root = os.path.join(work, dirs[0])
    for f in ("roles.sql", "schema.sql", "data.sql", "extras.sql", "manifest.json"):
        if not os.path.exists(os.path.join(root, f)):
            die(f"{f} missing from the backup")
    return root


def drop_empty_copies(data_sql: str) -> str:
    """Removes COPY blocks with no rows. They change nothing, and some are for
    Supabase's own internal tables that we may not write to (even empty)."""
    out: list[str] = []
    lines = data_sql.split("\n")
    i = 0
    while i < len(lines):
        if (lines[i].startswith("COPY ") and i + 1 < len(lines)
                and lines[i + 1].rstrip("\r") == "\\."):
            i += 2
            continue
        out.append(lines[i])
        i += 1
    return "\n".join(out)


_PERMISSION_LINE = re.compile(r'^(GRANT|REVOKE) .* ON (TABLE|SEQUENCE|FUNCTION) "public"\.')


def exact_permissions(schema_sql: str) -> str:
    """A new project gives every new table and function to everyone (its
    default privileges). The dump only lists what WAS granted, so the apps'
    roles first lose everything, then get back exactly the saved grants."""
    saved = [line for line in schema_sql.split("\n") if _PERMISSION_LINE.match(line)]
    return "\n".join([
        "revoke all on all tables    in schema public from anon, authenticated, service_role;",
        "revoke all on all sequences in schema public from anon, authenticated, service_role;",
        "revoke all on all functions in schema public from anon, authenticated, service_role;",
        *saved,
    ])


def check_files_in_backup(root: str, manifest: dict) -> None:
    bad = 0
    for f in manifest["files"]:
        p = os.path.join(root, "files", f["bucket"], *f["name"].split("/"))
        if not os.path.exists(p) or sha256_file(p) != f["sha256"]:
            print(f"    MISSING/CHANGED in backup: {f['bucket']}/{f['name']}")
            bad += 1
    if bad:
        die(f"{bad} file(s) in the backup do not match its list")


def api_request(api: str, key: str, method: str, bucket: str, name: str,
                data: bytes | None = None) -> bytes:
    url = (f"{api.rstrip('/')}/storage/v1/object/"
           f"{urllib.parse.quote(bucket)}/{urllib.parse.quote(name, safe='/')}")
    headers = {"Authorization": f"Bearer {key}", "apikey": key}
    if data is not None:
        headers["x-upsert"] = "true"
        headers["Content-Type"] = mimetypes.guess_type(name)[0] or "application/octet-stream"
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def verify(db_url: str, api: str, key: str, manifest: dict) -> int:
    """Compares the restored system with the backup. Returns problems found."""
    problems = 0
    now = {}
    for line in sql(db_url, COUNTS_SQL).splitlines():
        if "|" in line:
            t, n = line.rsplit("|", 1)
            now[t] = int(n)
    for t, n in sorted(manifest["tables"].items()):
        if now.get(t) != n:
            print(f"    TABLE {t}: backup {n} rows, restored {now.get(t)}")
            problems += 1
    print(f"    tables: {len(manifest['tables']) - problems}/{len(manifest['tables'])} match")
    saved = manifest.get("permissions")
    if saved is None:
        print("    permissions: not in this (older) backup - not checked")
    else:
        restored = read_permissions(db_url)
        wrong = sorted(k for k in set(saved) | set(restored) if saved.get(k) != restored.get(k))
        for k in wrong[:10]:
            print(f"    PERMISSIONS {k}: backup {saved.get(k)!r}, restored {restored.get(k)!r}")
        if len(wrong) > 10:
            print(f"    ... and {len(wrong) - 10} more")
        print(f"    permissions: {len(saved) - len(wrong)}/{len(saved)} match")
        problems += len(wrong)
    if manifest["files"] and api:
        bad = 0
        for f in manifest["files"]:
            try:
                data = api_request(api, key, "GET", f["bucket"], f["name"])
                ok = hashlib.sha256(data).hexdigest() == f["sha256"]
            except Exception:  # noqa: BLE001
                ok = False
            if not ok:
                print(f"    FILE {f['bucket']}/{f['name']}: missing or different")
                bad += 1
        print(f"    files: {len(manifest['files']) - bad}/{len(manifest['files'])} match")
        problems += bad
    return problems


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 1:
        die("usage: python restore.py <backup.tar.gz.enc> [--check-only|--verify-only]")
    path = os.path.abspath(args[0])
    if not os.path.exists(path):
        die(f"{path} not found")
    env("BACKUP_PASSWORD")
    check_only = "--check-only" in sys.argv
    verify_only = "--verify-only" in sys.argv

    work = tempfile.mkdtemp(prefix="sweissa-restore-")
    try:
        print("1/5 open the backup ...")
        root = open_backup(path, work)
        manifest = json.load(open(os.path.join(root, "manifest.json"), encoding="utf-8"))
        if manifest.get("format") != FORMAT_VERSION:
            die(f"backup format {manifest.get('format')} is not supported")
        check_files_in_backup(root, manifest)
        print(f"    backup of {manifest['created_at']}: {len(manifest['tables'])} tables, "
              f"{sum(manifest['tables'].values())} rows, {len(manifest['files'])} files")
        if check_only:
            print("OK  the backup opens and is complete")
            return

        db_url = env("RESTORE_DB_URL")
        api = env("RESTORE_API_URL", required=False)
        key = env("RESTORE_SERVICE_KEY", required=False)
        if manifest["files"] and not (api and key):
            die("set RESTORE_API_URL and RESTORE_SERVICE_KEY to restore the files")

        if not verify_only:
            print("2/5 check the target is empty ...")
            ours = sql(db_url, "select count(*) from pg_tables where schemaname in ('public','private');").strip()
            if ours != "0":
                die(f"the target database already has {ours} of our tables. "
                    "Restore only into a NEW, empty project - never over a working one.")

            print("3/5 load roles, structure, data, extras (all or nothing) ...")
            # newline="": keep line breaks exactly as saved (CRLF in function code too)
            parts = [open(os.path.join(root, f), encoding="utf-8", newline="").read()
                     for f in ("roles.sql", "schema.sql", "data.sql", "extras.sql")]
            script = "\n".join([
                "\\set ON_ERROR_STOP on",
                "begin;",
                parts[0],
                parts[1],
                exact_permissions(parts[1]),
                # rows go in exactly as saved: no triggers, no key-order checks
                "set session_replication_role = replica;",
                drop_empty_copies(parts[2]),
                "set session_replication_role = origin;",
                parts[3],
                "commit;",
            ])
            sql(db_url, script)

            print("4/5 upload the files ...")
            for i, f in enumerate(manifest["files"], 1):
                p = os.path.join(root, "files", f["bucket"], *f["name"].split("/"))
                with open(p, "rb") as fh:
                    try:
                        api_request(api, key, "POST", f["bucket"], f["name"], fh.read())
                    except Exception as e:  # noqa: BLE001
                        die(f"upload {f['bucket']}/{f['name']}: {e}")
            print(f"    {len(manifest['files'])} files uploaded")

        print("5/5 compare with the backup ...")
        problems = verify(db_url, api, key, manifest)
        if problems:
            die(f"{problems} difference(s) - see above")
        print("OK  restore complete: every table, permission and file matches the backup")
        if manifest.get("vault_secret_names"):
            print("    NOTE: enter these vault secrets again by hand: "
                  + ", ".join(manifest["vault_secret_names"]))
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main()
