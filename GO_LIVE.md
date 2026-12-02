# Going live: Sweissa admin dashboard

This puts the new admin dashboard on the **live** Supabase project
(`orqvkzdkjngdinhcuhwc`): database changes (migrations 06–23), the
`admin-users` Edge Function, the login settings and the admin web app.

Everything here was tested on a local copy of the live structure
(428 database and security checks, plus browser tests). Plan about
**1 hour**, at a quiet time. Nobody should be using the admin app during
steps 3–5.

**You need:** owner/admin access to the Supabase project, and a computer
with Flutter (for step 6). The Supabase CLI is only needed for the
optional command-line versions of steps 1 and 4.

---

## Before you start: how the migration files behave

- Each file is run in **Supabase Dashboard → SQL Editor → New query**:
  paste the **whole** file, press **Run**.
- Each file is **one transaction**: it either fully succeeds or changes
  **nothing**.
- Each file first checks the live data. If something must be fixed first,
  it stops with **`MIGRATION STOPPED - nothing was changed`** and says what
  to fix (see [When a file stops](#when-a-file-stops)). Fix it, then run
  the same file again.
- Each file can be run **again safely** (a second run changes nothing).
- **Do not run `13_citizen_submissions.sql`.** It belongs to the users app,
  which is not ready yet.

---

## Step 1: Backup

Make a backup you can restore if anything goes wrong.

- **Pro plan:** Dashboard → **Database → Backups**. Check that today's
  backup exists, or create a restore point.
- **Free plan (no automatic backups):** make one with the CLI. Use the
  connection string from Dashboard → **Connect** → *Session pooler*:

  ```bash
  supabase db dump --db-url "postgresql://postgres.orqvkzdkjngdinhcuhwc:<PASSWORD>@<HOST>:5432/postgres" -f backup_schema.sql
  supabase db dump --db-url "<same>" --data-only -f backup_data.sql
  ```

  Keep both files somewhere safe and **never** put them on GitHub: they
  contain personal data.

---

## Step 2: See what live already has

Run this in the SQL Editor. It changes nothing.

```sql
select m.step, case when m.ok then 'already applied' else 'NOT applied yet' end as status
from (values
  ('06 freeze sessions',      to_regprocedure('public.revoke_user_sessions(uuid)') is not null),
  ('07 device lock',          to_regprocedure('public.check_device(text,text,boolean)') is not null),
  ('09 citizens',             to_regprocedure('public.normalize_national_id(text)') is not null),
  ('10 profiles security',    to_regprocedure('public.is_trusted_context()') is not null),
  ('11 single admin',         to_regprocedure('public.allow_account_creation(text)') is not null),
  ('12 archive freezes',      to_regprocedure('public.citizens_freeze_account_on_archive()') is not null),
  ('14 storage',              exists (select 1 from storage.buckets where id = 'private-files')),
  ('15 finance',              exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'payments' and column_name = 'cancelled_at')),
  ('16 bulk generation',      to_regprocedure('public.generate_yearly_fees(text,integer,numeric,text,date,text,boolean)') is not null),
  ('17 request workflows',    to_regclass('public.status_history') is not null),
  ('18 staff links',          exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'tasks' and column_name = 'assigned_employee')),
  ('19 monthly fees',         exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'annual_fees' and column_name = 'fee_month')),
  ('21 overview summary',     to_regprocedure('public.overview_owed()') is not null),
  ('22 account requests',     to_regclass('public.account_requests') is not null),
  ('23 account phones',       to_regprocedure('public.login_email(text)') is not null)
) as m(step, ok)
union all
select 'admins on live: ' || count(*), case when count(*) = 1 then 'ok' else 'MUST BE 1 before 11' end
  from public.profiles where role = 'admin';
```

If **07 device lock** says *NOT applied yet*, run `07_device_lock.sql`
first: 10 and 11 need it.

### Choose the one administrator

Sweissa has **one** administrator (migration 11 enforces it). If the last
line says there is more than one admin, decide which account stays admin,
then turn the others into normal users **before** step 3:

```sql
-- see the admin accounts
select id, full_name, phone, email from public.profiles where role = 'admin';

-- keep ONE; make the others normal users (replace the id)
update public.profiles set role = 'user' where id = '<id of the account that is NOT the admin>';
```

---

## Step 3: Run the migrations, in this order

Run each file in the SQL Editor, **in exactly this order**. Wait for
*Success* before the next one. Files that step 2 showed as *already
applied* can be run again safely.

| # | File | What it does |
|---|------|--------------|
| 1 | `06_freeze_sessions.sql` | Freezing an account also logs it out |
| 2 | `09_citizens.sql` | Citizens table: national ID checks, no deleting (archive instead) |
| 3 | `10_profiles_security.sql` | Users cannot change their own role, status or device |
| 4 | `11_single_admin.sql` | Exactly one admin; nobody can sign up by himself |
| 5 | `12_archive_freezes_account.sql` | Archiving a citizen freezes his app account |
| 6 | `14_storage.sql` | File uploads: private files and public images |
| 7 | `15_finance.sql` | Bills, payments, receipts, money calculations |
| 8 | `16_bulk_generation.sql` | Yearly fees, rent bills and salaries in one click |
| 9 | `17_request_workflows.sql` | Status rules and history for requests |
| 10 | `18_staff_links.sql` | Tasks and requests assigned to employees |
| 11 | `19_monthly_fees.sql` | Monthly fee for every household |
| 12 | `21_overview_summary.sql` | Overview totals counted in the database |
| 13 | `22_account_requests.sql` | Sign-up requests reviewed by the admin |
| 14 | `23_account_phones.sql` | Every account gets its real phone; login with any number format |
| 15 | `08_admin_access.sql` | Admin access to every table (runs late, by design) |
| 16 | `20_rls_speed.sql` | Faster access rules |
| 17 | `24_hardening.sql` | Two small fixes from the Supabase security advisor. **Always last.** |

> If you ever run `08_admin_access.sql` (or any older file) again later,
> run `20_rls_speed.sql` and `24_hardening.sql` again right after it.

### When a file stops

The message says exactly what is wrong. The usual cases:

| File | Message (short) | What to do |
|------|-----------------|------------|
| 09 | *National ID … is used by several citizens* | Correct or remove the duplicate national ID on one of the listed citizens |
| 09 | *Profile … is linked to several citizens* | Keep the link on the right citizen, clear `profile_id` on the others |
| 11 | *There are N administrators* | See [Choose the one administrator](#choose-the-one-administrator) |
| 15 | *invoices are paid MORE than their total* / *discount below 0* / *salaries would be negative* | Correct the listed amounts |
| 23 | *accounts are the same phone number written differently* | The listed accounts use one number twice (e.g. `03222222` and `3222222`). If they are two people, correct the wrong number with **Edit** in *Users & accounts*. If it is one person twice, delete the extra login in Dashboard → **Authentication → Users** (the citizen record is kept). |
| any | *Run XX first* | A file was skipped: run the files in the order above |

Then run the same file again.

---

## Step 4: Deploy the `admin-users` Edge Function

Do this **after** step 3: the new function needs migration 23.

- **Dashboard:** **Edge Functions → admin-users** (or *Deploy a new
  function* named `admin-users`). Paste the content of
  `supabase/functions/admin-users/index.ts`, then **Deploy**.
- **Or with the CLI:**

  ```bash
  supabase login
  supabase functions deploy admin-users --project-ref orqvkzdkjngdinhcuhwc
  ```

`SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` are provided by Supabase
automatically. **Never** put the service role key in the app or on GitHub.

---

## Step 5: Login settings

Dashboard → **Authentication**:

| Setting | Value | Why |
|---------|-------|-----|
| Minimum password length | **8** | The same rule as the apps, enforced by the server for everyone |
| Leaked password protection | **On** (if your plan offers it) | Refuses passwords known from data breaches |
| Allow new users to sign up | **Off** | People cannot create accounts themselves yet (a second lock next to the database rule). Turn it on only when the WhatsApp sign-up launches. |
| Rate limits → sign-ins | keep the default (30 per 5 min per IP) | Protection against password guessing |
| JWT expiry / refresh token rotation | keep the defaults (1 hour, rotation on) | |

Turning sign-ups off does **not** affect the admin: accounts created in
*Users & accounts* go through the Edge Function, which is allowed.

---

## Step 6: Publish the admin web app

The app talks to the live project by default (no extra settings):

```bash
cd admin
flutter pub get
flutter build web --release
```

Upload the content of `admin/build/web/` to the web host that serves the
admin dashboard (any static hosting works). If the app is served from a
sub-folder, build with `--base-href /that-folder/`.

---

## Step 7: Smoke test (about 10 minutes)

Log in to the published app as the administrator, then check:

1. **Login.** The number typed as `+961 …` also works. A wrong password
   shows *Wrong phone number or password*.
2. **Overview.** It loads, with alerts, money totals and charts.
3. **Citizens.** The list opens. Open one citizen and check its account
   and money boxes.
4. **Money.** Create a bill for a test citizen with one line, receive a
   payment (a receipt number `RCP-…` appears), print the receipt PDF.
   Then **cancel the payment** (with a reason) and **cancel the bill**.
5. **Users & accounts.** The list opens. Reset the password of a test
   account, if one exists.
6. **Account requests.** The section opens (it is empty for now).
7. **Arabic.** Switch to العربية and check that the screens turn
   right-to-left.
8. **Users app.** Log in once with a normal citizen account, to make sure
   it still works.

If something fails, note the message and the page. The database steps
can be checked one by one with the step 2 query.

---

## If you must go back

- A migration that **stopped** changed nothing: nothing to undo.
- To undo everything, restore the backup from step 1 (Pro: Dashboard →
  Database → Backups; Free: run `backup_schema.sql`, then `backup_data.sql`,
  on a fresh project), and redeploy the previous `admin-users` function
  from GitHub.

---

## Later (not part of this go-live)

- **Users app:** guest complaints (`13_citizen_submissions.sql`), the
  WhatsApp sign-up and the *Forgot password* screens.
- **WhatsApp codes:** a Twilio account with a WhatsApp Business sender.
  Then turn *Allow new users to sign up* back on.
- **One login form for every account:** when the updated users app is
  released, every login can use one standard form (`961…@app.local`).
  The number lookup used by the login today is then no longer needed.
