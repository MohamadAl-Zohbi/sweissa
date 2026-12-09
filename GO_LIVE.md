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

- **Users app:** see [Going live: users app](#going-live-users-app) below.
- **One login form for every account:** when the updated users app is
  released, every login can use one standard form (`961…@app.local`).
  The number lookup used by the login today is then no longer needed.

---
---

# Going live: users app

This adds the citizens' app to the live project: 15 database files, two
Edge Functions, their secrets, the users web app on `sweissa.com` and a new
version of the admin app. The admin part above is already live
(2026-12-02).

Rehearsed on a local copy that matches the live structure exactly (same
tables, columns, functions, access rules, triggers, indexes and buckets as
`orqvkzdkjngdinhcuhwc` on 2026-12-09), with live-like data: every file
succeeded, every file run a second time changed nothing, the existing
logins still worked, and the browser tests of both apps passed.

Plan about **1½ hours**. Nobody should use the admin app during steps 3–5.

**You need:** owner access to the Supabase project, a computer with
Flutter, access to the Netlify sites, and the phone that is connected to
WaAPI.

## Before the day

| What | Where | Check |
|------|-------|-------|
| WhatsApp sender | waapi.app: scan the QR code with the municipality's WhatsApp phone | The instance shows **connected**. The phone stays on and online: when it is off, no codes are sent. |
| WaAPI secrets | Supabase → Edge Functions → **Secrets** | `WAAPI_INSTANCE_ID` and `WAAPI_TOKEN` exist |
| Push notifications (optional, free) | console.firebase.google.com: a project with a **Web app** and **Cloud Messaging** | Done 2026-12-09: project `sweissa-b2794`, public values in [step 6](#step-6-publish-the-users-app-on-sweissacom). The **service account** JSON file stays private until step 4 |
| Website | Netlify | A site for `sweissa.com` you can upload to |

Without push, notifications still appear inside the app; they just do not
pop up on the phone. Push can be added later with steps 4–5 and 6.

---

## Step 1: Backup

Make a fresh encrypted backup of live, as described in
[BACKUP.md → Manual backup](BACKUP.md). Keep it off GitHub.

## Step 2: See what live already has

Run in the SQL Editor (changes nothing):

```sql
select m.step, case when m.ok then 'already applied' else 'NOT applied yet' end as status
from (values
  ('22 account requests (admin go-live)', to_regclass('public.account_requests') is not null),
  ('23 account phones (admin go-live)',   to_regprocedure('public.login_email(text)') is not null),
  ('25 my household',        to_regprocedure('public.my_household()') is not null),
  ('13 citizen submissions', to_regprocedure('public.complaints_submission_guard()') is not null),
  ('26 notifications',       to_regclass('public.notifications') is not null),
  ('28 poll voting',         to_regprocedure('public.cast_poll_vote(uuid,uuid[])') is not null),
  ('29 appointments',        to_regprocedure('public.request_appointment(text,text,date,time)') is not null),
  ('30 payment proofs',      to_regclass('public.payment_proofs') is not null),
  ('31 bill reminders',      to_regclass('public.bill_reminders') is not null),
  ('32 announcements',       to_regclass('public.announcements') is not null),
  ('33 push',                to_regclass('public.push_devices') is not null),
  ('34 service requests',    to_regprocedure('public.my_service_requests()') is not null),
  ('35 WhatsApp sign-up',    to_regprocedure('public.phone_code_issue(text,text,text)') is not null),
  ('36 device move',         to_regprocedure('public.device_move(uuid,text,text)') is not null)
) as m(step, ok);
```

The first two lines must say *already applied*; the others *NOT applied
yet* (on 2026-12-09 that was the case).

## Step 3: Run the database files, in this order

Same rules as for the admin go-live: paste the **whole** file in the SQL
Editor, **Run**, wait for *Success*. Each file is one transaction (all or
nothing) and can be run again safely.

| # | File | What it does |
|---|------|--------------|
| 1 | `25_my_household.sql` | Every citizen belongs to a household and sees it in the app |
| 2 | `13_citizen_submissions.sql` | Citizens and guests send reports; requests from the app |
| 3 | `26_notifications.sql` | In-app notifications (new bill, payment, status changes) |
| 4 | `27_contact_info.sql` | Municipality contact details shown in the app |
| 5 | `28_poll_voting.sql` | Citizens vote in polls |
| 6 | `29_citizen_appointments.sql` | Citizens ask for an appointment; the admin decides |
| 7 | `30_payment_proofs.sql` | "I paid": a photo of an OMT / Whish / bank receipt, checked by the admin |
| 8 | `31_bill_reminders.sql` | Daily reminders for unpaid bills and fees. Switches on **pg_cron** (runs every day at 06:00 UTC) |
| 9 | `32_announcements.sql` | Short announcements sent to all citizens or one neighborhood |
| 10 | `33_push.sql` | Push notifications. Switches on **pg_net**. Push stays off until step 5 |
| 11 | `34_service_requests.sql` | Citizens request papers (certificates) |
| 12 | `35_whatsapp_signup.sql` | Sign-up and forgot password with a WhatsApp code |
| 13 | `36_device_move.sql` | Move an account to a new phone with a WhatsApp code |
| 14 | `20_rls_speed.sql` | Again: faster access rules, now also for the new tables |
| 15 | `24_hardening.sql` | Again: security fixes for the new functions. **Always last.** |

If file 8 or 10 says it may not create the extension, switch on **pg_cron**
or **pg_net** in Dashboard → **Database → Extensions**, then run the file
again.

Then open Dashboard → **Advisors → Security advisor**: there should be no
new *error*.

## Step 4: Edge Functions and secrets

`admin-users` does not change. Deploy the two new functions **with the JWT
check off** (they check the caller themselves; the sign-up is used before
the person has an account):

```bash
supabase login
supabase functions deploy signup    --project-ref orqvkzdkjngdinhcuhwc --no-verify-jwt
supabase functions deploy send-push --project-ref orqvkzdkjngdinhcuhwc --no-verify-jwt
```

(In the Dashboard: **Edge Functions → Deploy a new function**, paste
`supabase/functions/<name>/index.ts`, and turn **Verify JWT** off in its
settings.)

Secrets (Edge Functions → **Secrets**):

| Secret | Value |
|--------|-------|
| `WAAPI_INSTANCE_ID`, `WAAPI_TOKEN` | already set |
| `APP_URL` | `https://sweissa.com` (opened when a notification is tapped) |
| `PUSH_WEBHOOK_SECRET` | push only: a long random password (40+ characters), also used in step 5 |
| `FIREBASE_SERVICE_ACCOUNT` | push only: the **whole** content of the Firebase service account JSON file |

## Step 5: Switch push on (push only)

In the SQL Editor, with the same secret as `PUSH_WEBHOOK_SECRET`:

```sql
select public.set_push_config(
  'https://orqvkzdkjngdinhcuhwc.supabase.co/functions/v1/send-push',
  '<the PUSH_WEBHOOK_SECRET value>');
```

The secret is stored in the Supabase Vault, not in a table.
`select public.set_push_config(null, null);` switches push off again.

## Step 6: Publish the users app on sweissa.com

The Firebase values below belong to the project `sweissa-b2794` (created
2026-12-09). They are public by design, and `users/web/firebase-config.js`
already holds the same four web app values.

```bash
cd users
flutter pub get
flutter build web --release \
  --dart-define=FIREBASE_API_KEY=AIzaSyDYdjdOmczhjtkwYdEy5ucEPYDhRbS3AqE \
  --dart-define=FIREBASE_APP_ID=1:184095529016:web:34f6ab07a5b1a90fecaecd \
  --dart-define=FIREBASE_SENDER_ID=184095529016 \
  --dart-define=FIREBASE_PROJECT_ID=sweissa-b2794 \
  --dart-define=FIREBASE_VAPID_KEY=BIfQWdPYw93-V5qzIq0ZL9rMbbY1ho4Flj7gU2vch11D_5w0Rk2RRQ9800rPF0smvUQoHou4qGuWgEY-WOnqZNI
```

Checked on 2026-12-09 against a local copy: with these values Google gives
the browser a push token. Without push, leave out the five `--dart-define`
lines and empty the values in `users/web/firebase-config.js`. The app talks to
the live project by default. Upload `users/build/web/` to the `sweissa.com`
site.

## Step 7: Publish the new admin app

Same as [step 6 of the admin go-live](#step-6-publish-the-admin-web-app):
build `admin` and upload `admin/build/web/` to `admin.sweissa.com`. The new
version has the pages for the citizens' requests, payment proofs,
announcements and papers.

## Step 8: Login settings

Keep **Allow new users to sign up: Off**. The WhatsApp sign-up creates
accounts through the `signup` function, which is allowed; nobody can create
an account any other way.

## Step 9: Smoke test (about 15 minutes)

On a phone, at `https://sweissa.com`:

1. **Sign up** with a real number that has no account: the WhatsApp code
   arrives, the account is created, the account request is sent.
2. **Admin:** *Account requests* shows the request. Link it to a citizen
   (or create one) and approve it.
3. **Log in** on the phone. Home, *My money* and the household load.
4. **Report** a problem with a photo; it appears in the admin under
   *Complaints*.
5. **Forgot password** with the WhatsApp code, then log in with the new
   password.
6. **Push** (if on): the admin creates a small bill for that citizen; the
   phone shows a notification. Cancel the bill afterwards.
7. **Arabic:** switch to العربية on both apps.
8. **Existing accounts:** log in once with an account that existed before
   today.

## If you must go back

- A file that stopped changed nothing.
- To hide the users app quickly, take the `sweissa.com` site offline; the
  admin keeps working.
- To undo the database, restore the backup from step 1 (see BACKUP.md).

## After the go-live

Start the nightly backups: merge the `backup-system` branch and add its
GitHub secrets ([BACKUP.md](BACKUP.md), one-time setup).
