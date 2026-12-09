# Backups: Sweissa municipality system

How the system's data is protected, how to bring it back after a problem,
and what to check every month.

**Who should read this:** whoever looks after the system (the
administrator, and Mohamad as the owner of the Supabase project and the
GitHub repository). Keep a printed copy with the encryption password
envelope (see [The encryption password](#the-encryption-password)).

---

## What protects the data

| What | When | Where | Kept for | Restores |
|------|------|-------|----------|----------|
| **Nightly backup** (encrypted) | every night, 00:30 UTC | Cloudflare R2, bucket `sweissa-backups`, folder `daily/` | 30 days | everything: data, logins, uploaded files |
| **Monthly backup** (encrypted) | the 1st of each month | same bucket, folder `monthly/` | 1 year | everything |
| **Excel export** | by hand, once a month | a USB drive at the municipality | as long as you keep it | nothing - it is for **reading**, not restoring |
| **Archive** in the admin app | always | inside the system | forever | single records archived by mistake (*Restore* button) |
| **Supabase daily backups** | only on the Pro plan | Supabase | 7 days | the whole database (not the uploaded files) |

The nightly backup is made by `.github/workflows/nightly-backup.yml`,
which runs `backup/backup.py` and `backup/upload_r2.sh`. If a night fails,
GitHub emails the person who last changed that workflow file. A failed
night never deletes older backups.

**What is inside a backup:** the whole database (all tables, the app
logins with their passwords, security rules), our login-table triggers,
the access rules of uploaded files, the scheduled jobs, every uploaded
file (logo, ID photos, payment proofs, attachments), and a list with the
row count of every table, who may use each table and function, and a
fingerprint of every file.

**What is NOT inside** (keep these somewhere else, see
[After a full restore](#after-a-full-restore-what-to-set-up-again)):

- the Edge Functions' code - it is in this repository (`supabase/functions/`);
- secrets: WhatsApp (WaAPI) and Firebase keys, the push-notification
  secret - they are in your password manager;
- the project's login settings (Dashboard → Authentication).

---

## The encryption password

Every backup is encrypted with one password (GitHub secret
`BACKUP_PASSWORD`). **Without it no backup can be opened - by anyone,
including us.**

- Write it on paper, seal it in an envelope, and keep it at the
  municipality (e.g. in the safe). Keep a second copy in a password
  manager.
- Two people should know where it is: the administrator and Mohamad.
- Never send it by WhatsApp or email, never put it in the code.
- If it must be changed: change the GitHub secret, then keep the **old**
  password too until the old backups have expired (1 year).

---

## When something goes wrong: what to do

### A. A record was deleted or changed by mistake

1. If it was **archived**: open the list → filter *Archived* → open the
   record → **Restore**.
2. If it was changed or truly deleted: restore last night's backup into a
   **new, separate** Supabase project (steps 1-4 below), find the old
   values there, and type them back into the live system. **Never**
   restore over the live system.

### B. The system is lost or broken (project deleted, data corrupted, hack)

1. **Stop the damage:** if it was a hack, change the database password
   and the Supabase secret key first (Dashboard → Settings).
2. Restore into a **new** Supabase project (below).
3. Set up the things a backup does not hold (below).
4. Point the apps to the new project and publish them again.

Plan about **2 hours**.

---

## How to restore (full)

### You need

- A computer with **Python 3.11+**, **OpenSSL** (included in Git for
  Windows), the **Supabase CLI**, and **Docker Desktop** running.
- The **encryption password**.
- This repository (folder `backup/`).

### Step 1: Download the backup

Cloudflare Dashboard → **R2** → bucket `sweissa-backups` → folder
`daily/` (or `monthly/`) → download **both** files of the night you want:

```
sweissa-backup-2026-12-09-0030.tar.gz.enc
sweissa-backup-2026-12-09-0030.tar.gz.enc.sha256
```

Put them in the same folder.

### Step 2: Check the backup opens

```bash
export BACKUP_PASSWORD='...'          # Windows PowerShell: $env:BACKUP_PASSWORD='...'
python backup/restore.py sweissa-backup-2026-12-09-0030.tar.gz.enc --check-only
```

It must end with `OK  the backup opens and is complete`. If it says the
file is damaged, take the night before.

### Step 3: Create the new, empty Supabase project

Dashboard → **New project** (choose region `ap-south-1`, the same as
before). Then copy:

- **Connect → Session pooler** connection string (put the database
  password in it),
- the project address `https://<new-ref>.supabase.co`,
- **Settings → API keys → secret key**.

### Step 4: Restore

Use the Session pooler string exactly as the dashboard shows it (the
server name below is only an example):

```bash
export RESTORE_DB_URL='postgresql://postgres.<new-ref>:<db-password>@aws-1-ap-south-1.pooler.supabase.com:5432/postgres'
export RESTORE_API_URL='https://<new-ref>.supabase.co'
export RESTORE_SERVICE_KEY='<secret key>'
python backup/restore.py sweissa-backup-2026-12-09-0030.tar.gz.enc
```

- It **refuses** a project that already has our tables - so it can never
  overwrite a working system.
- The database part is **all or nothing**: if anything fails, nothing is
  left half-loaded; fix the cause and run it again.
- It must end with
  `OK  restore complete: every table, permission and file matches the backup`.
  Otherwise it lists every table, permission or file that differs.
- Permissions come back **exactly** as saved: a new project gives the app
  roles wide default access, so the restore removes that first and then
  puts back only what the backup had.
- Backups made before 2026-12-09 have no permission list; for those it
  prints `permissions: not in this (older) backup - not checked`.

### After a full restore: what to set up again

1. **Edge Functions** - deploy all three from this repository:

   ```bash
   supabase login
   supabase functions deploy admin-users --project-ref <new-ref>
   supabase functions deploy signup      --project-ref <new-ref> --no-verify-jwt
   supabase functions deploy send-push   --project-ref <new-ref> --no-verify-jwt
   ```

2. **Function secrets** - Dashboard → Edge Functions → Secrets, from your
   password manager: `WAAPI_INSTANCE_ID`, `WAAPI_TOKEN`,
   `FIREBASE_SERVICE_ACCOUNT`, `PUSH_WEBHOOK_SECRET`, `APP_URL`.
3. **Push notifications** - in the SQL Editor (same secret as
   `PUSH_WEBHOOK_SECRET`):

   ```sql
   select public.set_push_config(
     'https://<new-ref>.supabase.co/functions/v1/send-push', '<secret>');
   ```

4. **Login settings** - Dashboard → Authentication, as in
   [GO_LIVE.md, step 5](GO_LIVE.md#step-5-login-settings) (minimum
   password length 8, sign-ups off, ...).
5. **The apps** - rebuild both with the new address and publishable key
   (Settings → API keys), then upload them as before:

   ```bash
   flutter build web --release \
     --dart-define=SUPABASE_URL=https://<new-ref>.supabase.co \
     --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key>
   ```

6. **Nightly backup** - update the GitHub secrets `BACKUP_DB_URL`,
   `BACKUP_API_URL` and `BACKUP_SERVICE_KEY` to the new project, then run
   it once by hand (Actions → Nightly backup → Run workflow).
7. **Check** - log in to the admin app, open a citizen, an invoice and a
   payment proof; log in to the users app as a test citizen. People may
   have to log in again once.

---

## Monthly checklist (10 minutes, first working day of the month)

- [ ] **GitHub → Actions → Nightly backup**: the last nights are green.
- [ ] **Cloudflare R2**: `daily/` has last night's file; `monthly/` has
      this month's file (made on the 1st).
- [ ] **Admin app → Municipality settings → Export all data**: save the
      Excel file on the USB drive (name it by month), keep the drive in
      the safe. Delete exports older than a year.
- [ ] **Every 3 months - practice restore** (30 minutes): download last
      night's backup and run step 2 (`--check-only`). Once a year, do a
      full practice restore into a temporary Supabase project (steps
      1-4), check the numbers, then delete that project.
- [ ] Check that the password envelope is still where it should be.

---

## Setting up the nightly backup (once)

Already done? Skip this. It needs the repository owner.

1. **Cloudflare:** create a free account → R2 → create bucket
   `sweissa-backups` → *Manage API tokens* → create a token with
   **Object Read & Write** on that bucket only. Note the Account ID,
   Access Key ID and Secret Access Key.
2. **Supabase (live project):** **Connect → Session pooler** connection
   string (GitHub cannot use the direct one), and **Settings → API keys →
   secret key**.
3. **GitHub → Settings → Secrets and variables → Actions**, add:

   | Secret | Value |
   |--------|-------|
   | `BACKUP_DB_URL` | the Session pooler string, with the database password |
   | `BACKUP_API_URL` | `https://orqvkzdkjngdinhcuhwc.supabase.co` |
   | `BACKUP_SERVICE_KEY` | the Supabase secret key |
   | `BACKUP_PASSWORD` | the encryption password (12+ characters) |
   | `R2_ACCOUNT_ID` | Cloudflare account ID |
   | `R2_ACCESS_KEY_ID` | from the R2 token |
   | `R2_SECRET_ACCESS_KEY` | from the R2 token |
   | `R2_BUCKET` | `sweissa-backups` |

4. Merge the workflow into `main` (GitHub only runs schedules from the
   main branch), then **Actions → Nightly backup → Run workflow**, tick
   *monthly*, and check both copies appear in R2.

The repository is public: the workflow never runs for pull requests, so
nobody outside can reach these secrets, and its log shows only counts and
file names. **Never** commit a backup file - `.gitignore` blocks them.

---

## Running a backup by hand (optional)

From any computer with the tools above:

```bash
export BACKUP_DB_URL='<session pooler string>'
export BACKUP_API_URL='https://orqvkzdkjngdinhcuhwc.supabase.co'
export BACKUP_SERVICE_KEY='<secret key>'
export BACKUP_PASSWORD='<encryption password>'
python backup/backup.py          # writes backups/sweissa-backup-....tar.gz.enc
```

Keep the file somewhere safe and private - it holds citizens' personal
data, even though it is encrypted.
