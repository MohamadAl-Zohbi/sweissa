# Database tests

Tests for the SQL files in `supabase/`. They run **only against a local
Supabase stack in Docker**: nothing here can reach the live project, and no
keys or passwords are stored in these files.

## Run

Requirements: Docker Desktop (running), the
[Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started),
Python 3.

```bash
bash supabase/tests/run_all.sh
# if the CLI is not on PATH:
SUPABASE_CLI=/path/to/supabase bash supabase/tests/run_all.sh
```

The first run downloads the Supabase Docker images (a few minutes).

`run_all.sh` resets the local database. To get test data back for clicking
through the admin app (one administrator + 3 citizens):

```bash
bash supabase/tests/seed_local.sh     # admin login (local only): 70000099 / AdminTest-123
```
The local stack is created in `supabase/tests/.local-stack/` (ignored by git)
and its database is **reset** at the start of every run.

## What is tested

| Part | File | Checks |
|---|---|---|
| 1 | `run_all.sh` | 09 stops on unsafe existing data (duplicates, missing links, unknown rules) and changes nothing; succeeds after fixing; runs twice |
| 2 | `run_all.sh` | 10 stops on an unknown rule on `profiles`; runs twice |
| 2b | `run_all.sh` | 11 stops with two administrators, keeps the existing one, adds avatar_url / updated_at |
| 3 | `run_all.sh` | 08 does not change the `citizens` rules |
| 4 | `run_all.sh` | Fresh database: 09, 10, 11, 08 install twice |
| 5 | `access_test.py` | Real logins (admin, citizen, frozen citizen, frozen admin with still-valid tokens, guest) through the Auth + REST API: citizens access, archiving, duplicates, profile security, temporary passwords, the single administrator, self-registration, admin password recovery, and the **real `admin-users` Edge Function** (served by the local stack) |

The local database starts from `live_baseline.sql`, an exact copy of the live
project structure, then the migrations run in the live order: 06, 09, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 08.
(02 is obsolete; 01, 03, 05 and 07 are already part of the live structure.)

`access_test.py` sets up the test administrator in SQL with the emergency
override described at the top of `11_single_admin.sql`, the same way the
real administrator is bootstrapped or replaced.
