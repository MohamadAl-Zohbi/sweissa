"""Access tests for the Supabase rules (09, 10, 11) and the admin-users
Edge Function, against a LOCAL Supabase stack. run_all.sh runs it.

NEVER run this against the live project: it creates and deletes users.

Environment (filled by run_all.sh, nothing is stored in this file):
  SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY
  DB_CONTAINER   docker container of the local database (for SQL steps)
"""
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = os.environ.get("SUPABASE_URL", "http://127.0.0.1:54321")
ANON = os.environ.get("SUPABASE_ANON_KEY")
SERVICE = os.environ.get("SUPABASE_SERVICE_ROLE_KEY")
DB = os.environ.get("DB_CONTAINER")
if not (ANON and SERVICE and DB):
    sys.exit("Set SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY and DB_CONTAINER (see run_all.sh).")
if not API.startswith(("http://127.0.0.1", "http://localhost")):
    sys.exit("Refusing to run: SUPABASE_URL is not a local address.")

PW = "Passw0rd!123"  # test-only password for throw-away local users
PHONES = {"admin": "70000001", "citizen": "70000002", "frozen_citizen": "70000003",
          "newbie": "70000006"}
R = "return=representation"
results = []


# ---------------------------------------------------------------- helpers
def call(method, path, token=None, body=None, apikey=None, prefer=None):
    key = apikey or ANON
    headers = {"apikey": key, "Content-Type": "application/json",
               "Authorization": f"Bearer {token or key}"}
    if prefer:
        headers["Prefer"] = prefer
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            txt = r.read().decode()
            return r.status, (json.loads(txt) if txt else None)
    except urllib.error.HTTPError as e:
        txt = e.read().decode()
        try:
            return e.code, json.loads(txt)
        except ValueError:
            return e.code, txt


def fn(token, **body):
    """Call the admin-users Edge Function."""
    return call("POST", "/functions/v1/admin-users", token, body=body)


def upload(token, bucket, path, data, content_type):
    """Upload raw bytes to Supabase Storage (like the admin app does)."""
    key = ANON
    headers = {"apikey": key, "Authorization": f"Bearer {token or key}",
               "Content-Type": content_type}
    req = urllib.request.Request(f"{API}/storage/v1/object/{bucket}/{path}", data=data,
                                 method="POST", headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return r.status, r.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()


def fetch(url, token=None):
    """GET a storage URL; returns (status, number of bytes)."""
    headers = {"apikey": ANON}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(url if url.startswith("http") else API + url, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return r.status, len(r.read())
    except urllib.error.HTTPError as e:
        return e.code, 0


def sql(statement):
    """Run SQL as the database owner (like the SQL Editor)."""
    p = subprocess.run(["docker", "exec", "-i", DB, "psql", "-U", "postgres", "-q", "-t", "-A",
                        "-v", "ON_ERROR_STOP=1"], input=statement, capture_output=True,
                       text=True, encoding="utf-8")
    return p.returncode, (p.stdout + p.stderr).strip()


def check(name, ok, detail=""):
    results.append((bool(ok), name, detail))


def first(rows):
    return rows[0] if isinstance(rows, list) and rows else {}


def create_user(phone):
    """Create a login like the Edge Function does (announce, then create)."""
    call("POST", "/rest/v1/rpc/allow_account_creation", apikey=SERVICE,
         body={"p_email": f"{phone}@app.local"})
    st, u = call("POST", "/auth/v1/admin/users", apikey=SERVICE,
                 body={"email": f"{phone}@app.local", "password": PW, "email_confirm": True,
                       "user_metadata": {"phone": phone, "full_name": f"User {phone}"}})
    assert st in (200, 201), (st, u)
    return u["id"]


def service_patch_profile(uid, **fields):
    return call("PATCH", f"/rest/v1/profiles?id=eq.{uid}", apikey=SERVICE, prefer=R, body=fields)


def login(phone, password=PW):
    st, t = call("POST", "/auth/v1/token?grant_type=password",
                 body={"email": f"{phone}@app.local", "password": password})
    return t.get("access_token") if st == 200 else None


def profile(uid):
    return first(call("GET", f"/rest/v1/profiles?id=eq.{uid}", apikey=SERVICE)[1])


OVERRIDE = "begin; set local app.allow_admin_change = 'on'; {} commit;"
TEST_USERS = "email like '7000____@app.local' or email like '7100____@app.local'"


def cleanup():
    sql("""begin;
      create temp table _t_inv on commit drop as
        select id from public.invoices where invoice_number ~ '^T[0-9]{6}-'
           or rental_contract_id in (select id from public.rental_contracts
                                      where contract_number ~ '^T[0-9]{6}-');
      delete from public.payments where invoice_id in (select id from _t_inv);
      delete from public.invoices where id in (select id from _t_inv);
      delete from public.annual_fees where fee_name ~ '^(Municipal|Bulk) fee [0-9]{6}$';
      delete from public.rental_contracts where contract_number ~ '^T[0-9]{6}-';
      delete from public.monthly_salaries where salary_year >= 2090;
      delete from public.tasks where title ~ '^T[0-9]{6}-';
      delete from public.employees where employee_number ~ '^T[0-9]{6}-';
      delete from public.households where household_number ~ '^T[0-9]{6}-';
      delete from public.status_history where record_id in
        (select id from public.complaints where title ~ '^WF [0-9]{6}'
         union all select id from public.citizen_transactions where transaction_number ~ '^T[0-9]{6}-');
      delete from public.complaints where title ~ '^WF [0-9]{6}';
      delete from public.status_history where record_id in
        (select id from public.citizen_suggestions where title ~ '^WF [0-9]{6}'
         union all select id from public.pen_appointments where subject ~ '^WF [0-9]{6}');
      delete from public.citizen_suggestions where title ~ '^WF [0-9]{6}';
      delete from public.pen_appointments where subject ~ '^WF [0-9]{6}';
      delete from public.citizen_transactions where transaction_number ~ '^T[0-9]{6}-';
      commit;""")
    sql(OVERRIDE.format(
        "update public.citizens set profile_id = null where profile_id in "
        f"(select id from auth.users where {TEST_USERS});"
        f"delete from auth.users where {TEST_USERS};"))


# ---------------------------------------------------------------- setup
cleanup()
ids = {k: create_user(p) for k, p in PHONES.items()}
# the single administrator is set up in the SQL Editor (override)
code, out = sql(OVERRIDE.format(
    f"update public.profiles set role = 'admin' where id = '{ids['admin']}';"))
assert code == 0, out
tok = {k: login(PHONES[k]) for k in PHONES}
service_patch_profile(ids["frozen_citizen"], is_active=False)  # frozen AFTER login
call("PATCH", "/rest/v1/citizens?national_id=in.(12345-AB,777,888,999)", apikey=SERVICE,
     body={"national_id": None, "archived_at": "2000-01-01T00:00:00Z"})

# ======================================================================
# PART 1 - citizens (09_citizens.sql)
# ======================================================================
st, rows = call("POST", "/rest/v1/citizens", tok["admin"], prefer=R, body={
    "full_name": "  Sara Khalil ", "father_name": "Omar", "date_of_birth": "1990-05-01",
    "national_id": " ١٢ ٣٤٥ -ab ", "notes": "INTERNAL: do not show",
    "profile_id": ids["citizen"], "gender": "female"})
check("admin can add a citizen", st == 201, (st, rows))
cit = first(rows) if st == 201 else {}
check("national ID normalized (Arabic digits, inner spaces, NBSP, case)",
      cit.get("national_id") == "12345-AB", cit.get("national_id"))
check("name trimmed", cit.get("full_name") == "Sara Khalil", cit.get("full_name"))
check("created_by = admin (automatic)", cit.get("created_by") == ids["admin"], cit.get("created_by"))

st, rows = call("POST", "/rest/v1/citizens", tok["admin"], prefer=R, body={
    "full_name": "Frozen Person", "profile_id": ids["frozen_citizen"], "national_id": "777"})
frozen_cit = first(rows)

st, _ = call("POST", "/rest/v1/citizens", tok["admin"], prefer=R,
             body={"full_name": "Copy", "national_id": " 12 345-ab"})
check("same national ID written differently is rejected", st == 409, st)
st, _ = call("POST", "/rest/v1/citizens", tok["admin"], prefer=R,
             body={"full_name": "Other", "profile_id": ids["citizen"]})
check("one app account cannot be linked to two citizens", st == 409, st)

st, rows = call("POST", "/rest/v1/citizens", tok["admin"], prefer=R, body={
    "full_name": "sara khalil", "father_name": "omar", "date_of_birth": "1990-05-01"})
check("same name+father+birth date is ALLOWED (warning only)", st == 201, st)
twin = first(rows)
st, dup = call("POST", "/rest/v1/rpc/find_possible_duplicate_citizens", tok["admin"], body={
    "p_full_name": "Sara Khalil", "p_father_name": "Omar", "p_date_of_birth": "1990-05-01"})
check("duplicate check finds both matching people", st == 200 and len(dup) == 2, (st, dup))
st, v = call("GET", "/rest/v1/citizens_possible_duplicates", tok["admin"])
check("possible-duplicates view lists the pair (admin)", st == 200 and len(v) == 1, (st, v))

st, rows = call("PATCH", f"/rest/v1/citizens?id=eq.{cit.get('id')}", tok["admin"], prefer=R,
                body={"address": "Main street", "created_by": ids["citizen"],
                      "created_at": "2000-01-01T00:00:00Z"})
row = first(rows)
check("admin can edit", st == 200 and row.get("address") == "Main street", st)
check("updated_by = admin (automatic)", row.get("updated_by") == ids["admin"], row.get("updated_by"))
check("created_by / created_at cannot be changed",
      row.get("created_by") == ids["admin"] and row.get("created_at") == cit.get("created_at"),
      (row.get("created_by"), row.get("created_at")))
st, body = call("DELETE", f"/rest/v1/citizens?id=eq.{cit.get('id')}", tok["admin"])
check("admin CANNOT permanently delete (archive instead)", st in (401, 403), (st, body))

st, rows = call("GET", "/rest/v1/citizens", tok["citizen"])
check("citizen cannot read the citizens table directly", st == 200 and rows == [], (st, rows))
st, mine = call("POST", "/rest/v1/rpc/my_citizen_record", tok["citizen"], body={})
check("citizen sees own record via my_citizen_record()",
      st == 200 and len(mine) == 1 and mine[0]["id"] == cit.get("id"), (st, mine))
check("internal notes / audit columns are NOT returned to the citizen",
      st == 200 and mine and not any(k in mine[0] for k in
                                     ("notes", "created_by", "updated_by", "archived_at", "profile_id")),
      list(mine[0].keys()) if mine else mine)
st, _ = call("POST", "/rest/v1/citizens", tok["citizen"], body={"full_name": "Me again"})
check("citizen cannot add citizens", st in (401, 403), st)
st, rows = call("PATCH", f"/rest/v1/citizens?id=eq.{cit.get('id')}", tok["citizen"], prefer=R,
                body={"national_id": "HACKED"})
check("citizen cannot edit official info", st == 200 and rows == [], (st, rows))
st, _ = call("DELETE", f"/rest/v1/citizens?id=eq.{cit.get('id')}", tok["citizen"])
check("citizen cannot delete", st in (401, 403), st)
st, body = call("PATCH", f"/rest/v1/profiles?id=eq.{ids['citizen']}", tok["citizen"], prefer=R,
                body={"role": "admin"})
check("citizen cannot make themselves admin", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/find_possible_duplicate_citizens", tok["citizen"], body={
    "p_full_name": "Sara Khalil", "p_father_name": "Omar", "p_date_of_birth": "1990-05-01"})
check("citizen gets nothing from the duplicate search", st == 200 and body == [], (st, body))
st, body = call("GET", "/rest/v1/citizens_possible_duplicates", tok["citizen"])
check("citizen gets nothing from the duplicates view", st == 200 and body == [], (st, body))

st, rows = call("PATCH", f"/rest/v1/citizens?id=eq.{cit.get('id')}", tok["admin"], prefer=R,
                body={"archived_at": "2026-11-30T10:00:00Z", "archive_reason": "moved away"})
check("admin can archive; archived_by set automatically",
      first(rows).get("archived_by") == ids["admin"], (st, rows))
st, mine = call("POST", "/rest/v1/rpc/my_citizen_record", tok["citizen"], body={})
check("archived record is hidden from the citizen", st == 200 and mine == [], (st, mine))
check("ARCHIVE: the citizen's app account is frozen automatically",
      profile(ids["citizen"]).get("is_active") is False)
check("ARCHIVE: the citizen can no longer log in", login(PHONES["citizen"]) is None)
code, out = sql(f"select count(*) from auth.sessions where user_id = '{ids['citizen']}'")
check("ARCHIVE: the citizen's sessions were ended", out == "0", out)
st, rows = call("PATCH", f"/rest/v1/citizens?id=eq.{cit.get('id')}", tok["admin"], prefer=R,
                body={"archived_at": None})
row = first(rows)
check("restore clears archived_by and reason",
      st == 200 and row.get("archived_by") is None and row.get("archive_reason") is None, row)
check("RESTORE: the account stays frozen until the admin unfreezes it",
      profile(ids["citizen"]).get("is_active") is False and login(PHONES["citizen"]) is None)
# the admin unfreezes it (same database effect as the Edge Function's set_active)
call("PUT", f"/auth/v1/admin/users/{ids['citizen']}", apikey=SERVICE, body={"ban_duration": "none"})
service_patch_profile(ids["citizen"], is_active=True)
check("UNFREEZE: the citizen can log in again", login(PHONES["citizen"]) is not None)
# the archive ended the old sessions, so the old token is dead for Auth:
# continue with a fresh login
tok["citizen"] = login(PHONES["citizen"])

st, mine = call("POST", "/rest/v1/rpc/my_citizen_record", tok["frozen_citizen"], body={})
check("FROZEN citizen (valid token) sees nothing", st == 200 and mine == [], (st, mine))
st, _ = call("GET", "/rest/v1/citizens")
check("guest cannot read citizens", st in (401, 403), st)
st, _ = call("POST", "/rest/v1/rpc/my_citizen_record", body={})
check("guest cannot call my_citizen_record", st in (401, 403, 404), st)
st, _ = call("GET", "/rest/v1/citizens_possible_duplicates")
check("guest cannot read duplicates view", st in (401, 403), st)

# ======================================================================
# PART 2 - profile security (10_profiles_security.sql)
# ======================================================================
def self_patch(who, **fields):
    return call("PATCH", f"/rest/v1/profiles?id=eq.{ids[who]}", tok[who], prefer=R, body=fields)


st, body = self_patch("frozen_citizen", is_active=True)
check("REGRESSION: frozen citizen cannot re-activate own account",
      st >= 400 and profile(ids["frozen_citizen"]).get("is_active") is False, (st, body))
for field, value in [("must_change_password", True), ("phone", "79999999"),
                     ("is_active", False), ("created_at", "2000-01-01T00:00:00Z")]:
    st, body = self_patch("citizen", **{field: value})
    check(f"citizen cannot change own {field}", st >= 400, (st, body))
for field, value in [("role", "user"), ("is_active", False), ("must_change_password", True)]:
    st, body = self_patch("admin", **{field: value})
    check(f"admin cannot change own {field} through the API", st >= 400, (st, body))

# (the live profiles table has no address column)
st, rows = self_patch("citizen", full_name="Sara K.", avatar_url="https://example.org/a.png")
check("citizen CAN still update own name / avatar",
      st == 200 and first(rows).get("avatar_url") == "https://example.org/a.png", (st, rows))
check("profiles.updated_at is maintained automatically",
      first(rows).get("updated_at") and first(rows).get("updated_at") != profile(ids["newbie"]).get("updated_at"),
      first(rows).get("updated_at"))

st, rows = call("PATCH", f"/rest/v1/profiles?id=eq.{ids['newbie']}", tok["admin"], prefer=R,
                body={"is_active": False})
check("admin CAN freeze a user account", st == 200 and first(rows).get("is_active") is False, (st, rows))
st, rows = call("PATCH", f"/rest/v1/profiles?id=eq.{ids['newbie']}", tok["admin"], prefer=R,
                body={"is_active": True})
check("admin CAN activate a user account", st == 200 and first(rows).get("is_active") is True, (st, rows))
st, rows = call("PATCH", f"/rest/v1/profiles?id=eq.{ids['admin']}", tok["citizen"], prefer=R,
                body={"is_active": False})
check("citizen cannot freeze others",
      (st >= 400 or rows == []) and profile(ids["admin"]).get("is_active") is True, (st, rows))
st, body = call("POST", "/rest/v1/rpc/admin_reset_device", tok["citizen"],
                body={"p_user_id": ids["citizen"]})
check("citizen cannot reset devices", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/profiles", tok["citizen"],
                body={"id": ids["citizen"], "full_name": "fake"})
check("app users cannot insert profiles", st >= 400, (st, body))
st, _ = call("POST", "/rest/v1/rpc/mark_password_changed", body={})
check("guest cannot call mark_password_changed", st in (401, 403, 404), st)
st, _ = call("POST", "/rest/v1/rpc/is_ready_user", body={})
check("guest cannot call is_ready_user", st in (401, 403, 404), st)

# ======================================================================
# PART 2b - citizens submit complaints and suggestions (13_citizen_submissions.sql)
# ======================================================================
ME = cit.get("id")             # the citizen record linked to ids["citizen"]
OTHER = twin.get("id")         # another citizen record (no account)

st, rows = call("POST", "/rest/v1/complaints", tok["citizen"], prefer=R, body={
    "citizen_id": ME, "title": "Pothole", "description": "Big hole in front of my house",
    "category": "roads"})
my_complaint = first(rows)
check("SUBMIT: a citizen can submit a complaint for their own record",
      st == 201 and my_complaint.get("status") == "pending", (st, rows))
st, rows = call("POST", "/rest/v1/citizen_suggestions", tok["citizen"], prefer=R, body={
    "citizen_id": ME, "title": "More trees", "description": "Plant trees on Main road"})
check("SUBMIT: a citizen can submit a suggestion for their own record",
      st == 201 and first(rows).get("status") == "open", (st, rows))

st, body = call("POST", "/rest/v1/complaints", tok["citizen"], body={
    "citizen_id": OTHER, "title": "Fake", "description": "In someone else's name"})
check("SUBMIT: cannot submit in another citizen's name", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/complaints", tok["citizen"], body={
    "title": "No citizen", "description": "No citizen_id"})
check("SUBMIT: cannot submit without a citizen record", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/complaints", tok["citizen"], body={
    "citizen_id": ME, "title": "x", "description": "x", "status": "resolved"})
check("SUBMIT: cannot set the status of a complaint", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/complaints", tok["citizen"], body={
    "citizen_id": ME, "title": "x", "description": "x", "assigned_to": ids["citizen"]})
check("SUBMIT: cannot assign a complaint", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/complaints", tok["citizen"], body={
    "citizen_id": ME, "title": "x", "description": "x", "resolution": "done"})
check("SUBMIT: cannot write the resolution", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/citizen_suggestions", tok["citizen"], body={
    "citizen_id": ME, "title": "x", "description": "x", "admin_response": "ok"})
check("SUBMIT: cannot write the admin response of a suggestion", st in (401, 403), (st, body))

st, rows = call("GET", "/rest/v1/complaints", tok["citizen"])
check("SUBMIT: a citizen reads only their own complaints",
      st == 200 and len(rows) >= 1 and all(r["citizen_id"] == ME for r in rows), (st, rows))
admin_complaint = first(call("POST", "/rest/v1/complaints", tok["admin"], prefer=R, body={
    "citizen_id": OTHER, "title": "Other person's complaint", "description": "private"})[1])
st, rows = call("GET", f"/rest/v1/complaints?id=eq.{admin_complaint.get('id')}", tok["citizen"])
check("SUBMIT: a citizen cannot read other people's complaints", st == 200 and rows == [], (st, rows))
st, rows = call("PATCH", f"/rest/v1/complaints?id=eq.{my_complaint.get('id')}", tok["citizen"],
                prefer=R, body={"status": "resolved"})
check("SUBMIT: a citizen cannot edit their complaint", st == 200 and rows == [], (st, rows))
st, _ = call("DELETE", f"/rest/v1/complaints?id=eq.{my_complaint.get('id')}", tok["citizen"])
c_left = first(call("GET", f"/rest/v1/complaints?id=eq.{my_complaint.get('id')}", apikey=SERVICE)[1])
check("SUBMIT: a citizen cannot delete their complaint", c_left.get("id") == my_complaint.get("id"), st)
st, rows = call("GET", "/rest/v1/complaints", tok["admin"])
check("SUBMIT: the administrator sees all complaints", st == 200 and len(rows) >= 2, (st, len(rows or [])))

st, body = call("POST", "/rest/v1/complaints", tok["frozen_citizen"], body={
    "citizen_id": frozen_cit.get("id"), "title": "x", "description": "x"})
check("SUBMIT: a FROZEN citizen cannot submit", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/complaints", tok["newbie"], body={
    "citizen_id": ME, "title": "x", "description": "x"})
check("SUBMIT: an account without a citizen record cannot submit", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/complaints", body={
    "citizen_id": ME, "title": "x", "description": "x"})
check("SUBMIT: a guest cannot submit", st in (401, 403), (st, body))

# ======================================================================
# PART 2c - file uploads (14_storage.sql)
# ======================================================================
PDF = b"%PDF-1.4\n% test document\n"
PNG = bytes.fromhex("89504e470d0a1a0a0000000d4948445200000001000000010806000000"
                    "1f15c4890000000d4944415478da63f8ffff3f0005fe02fea7d6a4ff0000000049454e44ae426082")

st, body = upload(tok["admin"], "private-files", "tests/contract.pdf", PDF, "application/pdf")
check("FILES: admin uploads a private file", st == 200, (st, body))
st, body = upload(tok["admin"], "public-media", "tests/cover.png", PNG, "image/png")
check("FILES: admin uploads a public image", st == 200, (st, body))

st, n = fetch("/storage/v1/object/public/public-media/tests/cover.png")
check("FILES: anyone can see a public image (users app news)", st == 200 and n > 0, (st, n))
st, n = fetch("/storage/v1/object/public/private-files/tests/contract.pdf")
check("FILES: a private file has no public link", st >= 400, st)
st, n = fetch("/storage/v1/object/authenticated/private-files/tests/contract.pdf", tok["admin"])
check("FILES: the admin can read the private file", st == 200 and n == len(PDF), (st, n))
st, body = call("POST", "/storage/v1/object/sign/private-files/tests/contract.pdf", tok["admin"],
                body={"expiresIn": 60})
signed = body.get("signedURL") if isinstance(body, dict) else None
st2, n = fetch(f"/storage/v1{signed}") if signed else (0, 0)
check("FILES: the admin can open it through a signed link", st == 200 and st2 == 200, (st, st2))

st, n = fetch("/storage/v1/object/authenticated/private-files/tests/contract.pdf", tok["citizen"])
check("FILES: a citizen cannot read private files", st >= 400, st)
st, body = call("POST", "/storage/v1/object/sign/private-files/tests/contract.pdf", tok["citizen"],
                body={"expiresIn": 60})
check("FILES: a citizen cannot get a signed link", st >= 400, (st, body))
st, n = fetch("/storage/v1/object/authenticated/private-files/tests/contract.pdf")
check("FILES: a guest cannot read private files", st >= 400, st)
st, body = upload(tok["citizen"], "private-files", "tests/hack.pdf", PDF, "application/pdf")
check("FILES: a citizen cannot upload private files", st >= 400, (st, body))
st, body = upload(tok["citizen"], "public-media", "tests/hack.png", PNG, "image/png")
check("FILES: a citizen cannot upload public images", st >= 400, (st, body))
st, body = upload(None, "public-media", "tests/guest.png", PNG, "image/png")
check("FILES: a guest cannot upload", st >= 400, (st, body))
st, body = upload(tok["admin"], "public-media", "tests/doc.pdf", PDF, "application/pdf")
check("FILES: the public bucket accepts images only", st >= 400, (st, body))
st, body = upload(tok["admin"], "public-media", "tests/big.png", PNG + b"0" * (5 * 1024 * 1024), "image/png")
check("FILES: public images are limited to 5 MB", st >= 400, (st, body))
st, body = upload(tok["admin"], "private-files", "tests/app.exe", b"MZ....", "application/x-msdownload")
check("FILES: program files are refused", st >= 400, (st, body))

# deleting unused files (the app cleans up replaced / removed files)
call("DELETE", "/storage/v1/object/private-files", tok["citizen"],
     body={"prefixes": ["tests/contract.pdf"]})
st, n = fetch("/storage/v1/object/authenticated/private-files/tests/contract.pdf", tok["admin"])
check("FILES: a citizen cannot delete private files", st == 200, st)
call("DELETE", "/storage/v1/object/public-media", None,
     body={"prefixes": ["tests/cover.png"]})
st, n = fetch("/storage/v1/object/public/public-media/tests/cover.png")
check("FILES: a guest cannot delete public images", st == 200, st)
st, body = call("DELETE", "/storage/v1/object/private-files", tok["admin"],
                body={"prefixes": ["tests/contract.pdf"]})
st2, n = fetch("/storage/v1/object/authenticated/private-files/tests/contract.pdf", tok["admin"])
check("FILES: the admin can delete an unused file", st == 200 and st2 >= 400, (st, st2))

# a Word / Excel file downloads with its original (Arabic) name
DOCX = b"PK\x03\x04 test"
DOCX_TYPE = "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
st, body = upload(tok["admin"], "private-files", "tests/1a2b3c4d_2LnZgtivINin2YrYrNin2LE.docx",
                  DOCX, DOCX_TYPE)
st, body = call("POST", "/storage/v1/object/sign/private-files/tests/1a2b3c4d_2LnZgtivINin2YrYrNin2LE.docx",
                tok["admin"], body={"expiresIn": 60})
signed = body.get("signedURL") if isinstance(body, dict) else ""
name = urllib.parse.quote("عقد ايجار.docx")
try:
    with urllib.request.urlopen(f"{API}/storage/v1{signed}&download={name}", timeout=60) as r:
        disp = r.headers.get("Content-Disposition") or ""
except urllib.error.HTTPError as e:
    disp = f"HTTP {e.code}"
check("FILES: a Word file downloads with its original Arabic name",
      urllib.parse.unquote(disp).find("عقد ايجار.docx") >= 0, disp)
call("DELETE", "/storage/v1/object/private-files", tok["admin"],
     body={"prefixes": ["tests/1a2b3c4d_2LnZgtivINin2YrYrNin2LE.docx", "tests/cover.png"]})

# ======================================================================
# PART 2d - bills, payments and money calculations (15_finance.sql)
# ======================================================================
TAG = str(int(time.time()))[-6:]
A = tok["admin"]


def num(v):
    return float(v) if v is not None else None


def inv_get(i):
    return first(call("GET", f"/rest/v1/invoices?id=eq.{i}", apikey=SERVICE)[1])


def pay(invoice, amount, token=None, **extra):
    return call("POST", "/rest/v1/payments", token or A, prefer=R,
                body={"invoice_id": invoice, "amount": amount, "currency": "USD",
                      "payment_method": "cash", **extra})


# --- calculations
st, rows = call("POST", "/rest/v1/invoices", A, prefer=R, body={
    "invoice_number": f"T{TAG}-1", "citizen_id": ME, "currency": "USD"})
I1 = first(rows).get("id")
check("MONEY: admin creates a bill (starts unpaid, total 0)",
      st == 201 and first(rows).get("status") == "unpaid", (st, rows))
st, rows = call("POST", "/rest/v1/invoice_items", A, prefer=R, body=[
    {"invoice_id": I1, "description": "Residence certificate", "quantity": 1, "unit_price": 10, "total_price": 999},
    {"invoice_id": I1, "description": "Building permit", "quantity": 2, "unit_price": 75, "total_price": 0}])
check("MONEY: a line total is always quantity x price (typed 999 ignored)",
      st == 201 and sorted(num(r["total_price"]) for r in rows) == [10, 150], (st, rows))
call("PATCH", f"/rest/v1/invoices?id=eq.{I1}", A, body={"discount": 10})
b = inv_get(I1)
check("MONEY: subtotal = sum of lines, total = subtotal - discount (160 - 10 = 150)",
      num(b.get("subtotal")) == 160 and num(b.get("total_amount")) == 150, b)
call("PATCH", f"/rest/v1/invoices?id=eq.{I1}", A, body={"paid_amount": 150, "total_amount": 1})
b = inv_get(I1)
check("MONEY: paid amount and total cannot be typed by hand",
      num(b.get("paid_amount")) == 0 and num(b.get("total_amount")) == 150, b)
st, body = call("PATCH", f"/rest/v1/invoices?id=eq.{I1}", A, body={"status": "paid"})
check("MONEY: 'paid' cannot be set by hand (record a payment)",
      st >= 400 and inv_get(I1).get("status") == "unpaid", (st, body))
st, body = call("PATCH", f"/rest/v1/invoices?id=eq.{I1}", A, body={"discount": 500})
check("MONEY: the discount cannot be more than the subtotal", st >= 400, (st, body))

# --- payments
st, body = pay(I1, 200)
check("MONEY: cannot pay more than what is left", st >= 400, (st, body))
st, body = pay(I1, 10, currency="LBP")
check("MONEY: the payment must be in the bill's currency", st >= 400, (st, body))
st, body = pay(I1, 10, citizen_id=OTHER)
check("MONEY: the payment must be for the bill's citizen", st >= 400, (st, body))
st, body = pay(I1, 0)
check("MONEY: the amount must be more than 0", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/payments", A, body={"amount": 10, "currency": "USD"})
check("MONEY: a payment must belong to a bill", st >= 400, (st, body))
st, rows = pay(I1, 100)
P1 = first(rows)
check("MONEY: admin records a payment: receipt number, citizen and receiver filled",
      st == 201 and str(P1.get("receipt_number", "")).startswith("RCP-")
      and P1.get("citizen_id") == ME and P1.get("received_by") == ids["admin"], (st, rows))
b = inv_get(I1)
check("MONEY: the bill follows: paid 100, partially paid",
      num(b.get("paid_amount")) == 100 and b.get("status") == "partially_paid", b)
st, body = call("PATCH", f"/rest/v1/payments?id=eq.{P1.get('id')}", A, body={"amount": 1})
check("MONEY: a payment cannot be changed", st >= 400, (st, body))
call("DELETE", f"/rest/v1/payments?id=eq.{P1.get('id')}", A)
check("MONEY: a payment cannot be deleted (not even by the admin)",
      first(call("GET", f"/rest/v1/payments?id=eq.{P1.get('id')}", apikey=SERVICE)[1]).get("id") == P1.get("id"))
st, body = call("PATCH", f"/rest/v1/invoices?id=eq.{I1}", A, body={"discount": 100})
check("MONEY: the total cannot drop below what was paid", st >= 400, (st, body))
st, body = call("PATCH", f"/rest/v1/invoices?id=eq.{I1}", A,
                body={"status": "cancelled", "cancel_reason": "x"})
check("MONEY: a bill with payments cannot be cancelled", st >= 400, (st, body))
call("DELETE", f"/rest/v1/invoices?id=eq.{I1}", A)
check("MONEY: a bill with payments cannot be deleted", inv_get(I1).get("id") == I1)

st, body = call("PATCH", f"/rest/v1/payments?id=eq.{P1.get('id')}", A,
                body={"cancelled_at": "2000-01-01T00:00:00Z"})
check("MONEY: cancelling a payment needs a reason", st >= 400, (st, body))
st, rows = call("PATCH", f"/rest/v1/payments?id=eq.{P1.get('id')}", A, prefer=R,
                body={"cancelled_at": "2000-01-01T00:00:00Z", "cancel_reason": "Typed 100 instead of 10"})
p = first(rows)
b = inv_get(I1)
check("MONEY: cancel a payment: kept as a receipt, the bill is unpaid again",
      st == 200 and p.get("cancelled_by") == ids["admin"] and p.get("cancelled_at", "")[:4] != "2000"
      and num(b.get("paid_amount")) == 0 and b.get("status") == "unpaid", (st, p, b))
st, body = call("PATCH", f"/rest/v1/payments?id=eq.{P1.get('id')}", A,
                body={"cancelled_at": None, "cancel_reason": None})
check("MONEY: a cancelled payment stays cancelled", st >= 400, (st, body))
st, rows = pay(I1, 150)
b = inv_get(I1)
check("MONEY: paying everything that is left -> paid",
      st == 201 and num(b.get("paid_amount")) == 150 and b.get("status") == "paid", (st, b))

# --- cancelling / reopening a bill
I2 = first(call("POST", "/rest/v1/invoices", A, prefer=R, body={
    "invoice_number": f"T{TAG}-2", "citizen_id": ME, "subtotal": 30})[1]).get("id")
st, body = call("PATCH", f"/rest/v1/invoices?id=eq.{I2}", A, body={"status": "cancelled"})
check("MONEY: cancelling a bill needs a reason", st >= 400, (st, body))
st, _ = call("PATCH", f"/rest/v1/invoices?id=eq.{I2}", A,
             body={"status": "cancelled", "cancel_reason": "Issued by mistake"})
check("MONEY: admin cancels a bill without payments", inv_get(I2).get("status") == "cancelled", st)
st, body = pay(I2, 10)
check("MONEY: a cancelled bill cannot be paid", st >= 400, (st, body))
call("PATCH", f"/rest/v1/invoices?id=eq.{I2}", A, body={"status": "unpaid"})
b = inv_get(I2)
check("MONEY: admin reopens a cancelled bill", b.get("status") == "unpaid" and b.get("cancel_reason") is None, b)

# --- yearly fees
fee = lambda amount: first(call("POST", "/rest/v1/annual_fees", A, prefer=R, body={
    "citizen_id": ME, "fee_name": f"Municipal fee {TAG}", "fiscal_year": 2027,
    "amount": amount, "currency": "USD", "paid_amount": 999})[1])
F1 = fee(60)
check("MONEY: a new yearly fee starts unpaid (typed paid amount ignored)",
      num(F1.get("paid_amount")) == 0 and F1.get("status") == "unpaid", F1)
st, body = call("POST", "/rest/v1/invoices", A, body={
    "invoice_number": f"T{TAG}-F0", "annual_fee_id": F1.get("id"), "currency": "LBP", "subtotal": 60})
check("MONEY: a fee's bill must be in the fee's currency", st >= 400, (st, body))
st, rows = call("POST", "/rest/v1/invoices", A, prefer=R, body={
    "invoice_number": f"T{TAG}-F1", "annual_fee_id": F1.get("id"), "subtotal": 60})
FB1 = first(rows)
check("MONEY: the fee's bill gets the fee's citizen", st == 201 and FB1.get("citizen_id") == ME, (st, rows))
st, body = call("POST", "/rest/v1/invoices", A, body={
    "invoice_number": f"T{TAG}-F1b", "annual_fee_id": F1.get("id"), "subtotal": 60})
check("MONEY: only one open bill per yearly fee", st == 409, (st, body))
st, body = call("PATCH", f"/rest/v1/annual_fees?id=eq.{F1.get('id')}", A, body={"amount": 70})
check("MONEY: a fee with a bill cannot change its amount", st >= 400, (st, body))
pay(FB1.get("id"), 60)
f = first(call("GET", f"/rest/v1/annual_fees?id=eq.{F1.get('id')}", apikey=SERVICE)[1])
check("MONEY: paying the fee's bill marks the fee paid",
      num(f.get("paid_amount")) == 60 and f.get("status") == "paid", f)
st, body = call("PATCH", f"/rest/v1/annual_fees?id=eq.{F1.get('id')}", A,
                body={"status": "exempted", "exempt_reason": "x"})
check("MONEY: a paid fee cannot be exempted", st >= 400, (st, body))

F2 = fee(40)
FB2 = first(call("POST", "/rest/v1/invoices", A, prefer=R, body={
    "invoice_number": f"T{TAG}-F2", "annual_fee_id": F2.get("id"), "subtotal": 40})[1])
st, body = call("PATCH", f"/rest/v1/annual_fees?id=eq.{F2.get('id')}", A, body={"status": "exempted"})
check("MONEY: an exemption needs a reason", st >= 400, (st, body))
st, _ = call("PATCH", f"/rest/v1/annual_fees?id=eq.{F2.get('id')}", A,
             body={"status": "exempted", "exempt_reason": "Family in need"})
b = inv_get(FB2.get("id"))
check("MONEY: exempting a fee cancels its open bill automatically",
      b.get("status") == "cancelled" and "Family in need" in (b.get("cancel_reason") or ""), (st, b))
st, body = call("PATCH", f"/rest/v1/invoices?id=eq.{FB2.get('id')}", A, body={"status": "unpaid"})
check("MONEY: the bill of an exempted fee cannot be reopened", st >= 400, (st, body))
F3 = fee(25)
st, body = call("PATCH", f"/rest/v1/annual_fees?id=eq.{F3.get('id')}", A, body={"status": "paid"})
check("MONEY: a fee cannot be set to paid by hand", st >= 400, (st, body))

# --- rent bills
RC = first(call("POST", "/rest/v1/rental_contracts", A, prefer=R, body={
    "contract_number": f"T{TAG}-R", "tenant_id": ME, "start_date": "2026-01-01",
    "end_date": "2027-12-31", "monthly_rent": 200, "currency": "USD"})[1])
st, body = call("POST", "/rest/v1/invoices", A, body={
    "invoice_number": f"T{TAG}-R0", "rental_contract_id": RC.get("id"), "subtotal": 200})
check("MONEY: a rent bill needs a due date (its month)", st >= 400, (st, body))
st, rows = call("POST", "/rest/v1/invoices", A, prefer=R, body={
    "invoice_number": f"T{TAG}-R1", "rental_contract_id": RC.get("id"), "subtotal": 200,
    "due_date": "2026-12-05"})
check("MONEY: a rent bill gets the tenant", st == 201 and first(rows).get("citizen_id") == ME, (st, rows))
st, body = call("POST", "/rest/v1/invoices", A, body={
    "invoice_number": f"T{TAG}-R2", "rental_contract_id": RC.get("id"), "subtotal": 200,
    "due_date": "2026-12-20"})
check("MONEY: only one open rent bill per contract and month", st == 409, (st, body))
st, body = call("POST", "/rest/v1/invoices", A, body={
    "invoice_number": f"T{TAG}-R3", "rental_contract_id": RC.get("id"), "subtotal": 200,
    "due_date": "2027-01-05"})
check("MONEY: the next month gets its own rent bill", st == 201, (st, body))

# --- salaries
st, rows = call("POST", "/rest/v1/monthly_salaries", A, prefer=R, body={
    "employee_id": ids["admin"], "salary_month": int(TAG[-1]) % 12 + 1, "salary_year": 2090,
    "base_salary": 600, "allowances": 50, "deductions": 20, "net_salary": 1})
check("MONEY: net salary = base + allowances - deductions (630)",
      st == 201 and num(first(rows).get("net_salary")) == 630, (st, rows))
st, body = call("POST", "/rest/v1/monthly_salaries", A, body={
    "employee_id": ids["admin"], "salary_month": 1, "salary_year": 2091,
    "base_salary": 100, "deductions": 500})
check("MONEY: a salary cannot be negative", st >= 400, (st, body))

# --- what citizens can see
I3 = first(call("POST", "/rest/v1/invoices", A, prefer=R, body={
    "invoice_number": f"T{TAG}-3", "citizen_id": OTHER, "subtotal": 20})[1]).get("id")
call("POST", "/rest/v1/invoice_items", A, body={"invoice_id": I3, "description": "x", "unit_price": 20})
st, rows = call("GET", "/rest/v1/invoices", tok["citizen"])
check("BILLS: a citizen sees their own bills only",
      st == 200 and any(r["id"] == I1 for r in rows) and all(r["citizen_id"] == ME for r in rows), (st, rows))
st, rows = call("GET", f"/rest/v1/invoice_items?invoice_id=eq.{I1}", tok["citizen"])
check("BILLS: a citizen sees the lines of their bill", st == 200 and len(rows) == 2, (st, rows))
st, rows = call("GET", f"/rest/v1/invoice_items?invoice_id=eq.{I3}", tok["citizen"])
check("BILLS: a citizen cannot see the lines of someone else's bill", st == 200 and rows == [], (st, rows))
st, rows = call("GET", "/rest/v1/payments", tok["citizen"])
check("BILLS: a citizen sees their own payments (also cancelled ones)",
      st == 200 and len(rows) >= 3 and all(r["citizen_id"] == ME for r in rows), (st, len(rows or [])))
st, rows = call("GET", "/rest/v1/annual_fees", tok["citizen"])
check("BILLS: a citizen sees their own yearly fees",
      st == 200 and any(r["id"] == F1.get("id") for r in rows), (st, rows))
st, rows = call("GET", "/rest/v1/rental_contracts", tok["citizen"])
check("BILLS: a citizen sees their own rent contract",
      st == 200 and [r["id"] for r in rows] == [RC.get("id")], (st, rows))
st, body = pay(I2, 5, token=tok["citizen"])
check("BILLS: a citizen cannot record a payment", st in (401, 403), (st, body))
st, rows = call("PATCH", f"/rest/v1/invoices?id=eq.{I2}", tok["citizen"], prefer=R,
                body={"status": "cancelled", "cancel_reason": "I don't want to pay"})
check("BILLS: a citizen cannot change their bill", st == 200 and rows == [] and inv_get(I2).get("status") == "unpaid", (st, rows))
st, body = call("POST", "/rest/v1/invoices", tok["citizen"], body={
    "invoice_number": f"T{TAG}-X", "citizen_id": ME})
check("BILLS: a citizen cannot create bills", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/citizen_transactions", tok["citizen"], body={"citizen_id": ME})
check("BILLS: a citizen cannot request papers / services", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/pen_appointments", tok["citizen"], body={"citizen_id": ME})
check("BILLS: a citizen cannot book appointments", st in (401, 403), (st, body))
call("POST", "/rest/v1/invoices", A, body={
    "invoice_number": f"T{TAG}-4", "citizen_id": frozen_cit.get("id"), "subtotal": 20})
st, rows = call("GET", "/rest/v1/invoices", tok["frozen_citizen"])
check("BILLS: a FROZEN citizen sees no bills", st == 200 and rows == [], (st, rows))
st, rows = call("GET", "/rest/v1/invoices")
check("BILLS: a guest sees no bills", st in (200, 401) and not rows, (st, rows))
st, rows = call("GET", "/rest/v1/payments", tok["newbie"])
check("BILLS: an account without a citizen record sees no payments", st == 200 and rows == [], (st, rows))

# --- reports
st, rows = call("GET", "/rest/v1/finance_cash_flow", A)
month = time.strftime("%Y-%m-01")
row = next((r for r in rows if r["month"] == month and r["currency"] == "USD"), {}) if st == 200 else {}
code, active = sql(f"select coalesce(sum(amount),0) from public.payments where cancelled_at is null "
                   f"and currency='USD' and date_trunc('month', payment_date) = date_trunc('month', now())")
check("REPORT: money in = payments that are not cancelled",
      st == 200 and num(row.get("money_in")) == float(active), (st, row, active))
st, rows = call("GET", "/rest/v1/finance_receivables", A)
check("REPORT: admin sees what is still to collect", st == 200 and len(rows) >= 1, (st, rows))
st, rows = call("GET", "/rest/v1/finance_cash_flow", tok["citizen"])
check("REPORT: a citizen sees no municipal totals", st == 200 and rows == [], (st, rows))
st, rows = call("GET", "/rest/v1/finance_receivables")
check("REPORT: a guest sees no municipal totals", st in (401, 403) or rows == [], (st, rows))

# ======================================================================
# PART 2e - bulk generation (16_bulk_generation.sql)
# ======================================================================
def rpc(name, token=A, **args):
    return call("POST", f"/rest/v1/rpc/{name}", token, body=args)


FEE = f"Bulk fee {TAG}"
FEE_ARGS = dict(p_fee_name=FEE, p_year=2027, p_amount=50, p_currency="USD",
                p_due_date="2027-03-31", p_target="households")
H1 = first(call("POST", "/rest/v1/households", A, prefer=R, body={
    "household_number": f"T{TAG}-H1", "head_of_household": ME})[1]).get("id")
H2 = first(call("POST", "/rest/v1/households", A, prefer=R, body={
    "household_number": f"T{TAG}-H2"})[1]).get("id")
code, n_households = sql("select count(*) from public.households")
n_households = int(n_households)
fees_of = lambda: int(sql(f"select count(*) from public.annual_fees where fee_name = '{FEE}'")[1])

st, body = rpc("generate_yearly_fees", tok["citizen"], **FEE_ARGS, p_preview=False)
check("BULK: a citizen cannot generate fees", st >= 400 and fees_of() == 0, (st, body))
st, body = rpc("generate_yearly_fees", **FEE_ARGS, p_preview=True)
check("BULK: fee preview counts every household and writes nothing",
      st == 200 and body.get("created") == n_households and fees_of() == 0, (st, body))
st, body = rpc("generate_yearly_fees", **FEE_ARGS, p_preview=False)
check("BULK: fees generated, one per household",
      st == 200 and body.get("created") == n_households and fees_of() == n_households, (st, body))
f1 = first(call("GET", f"/rest/v1/annual_fees?household_id=eq.{H1}&fee_name=eq.{urllib.parse.quote(FEE)}", apikey=SERVICE)[1])
check("BULK: a household's fee is billed to its head, starts unpaid",
      f1.get("citizen_id") == ME and f1.get("status") == "unpaid" and num(f1.get("amount")) == 50, f1)
st, body = rpc("generate_yearly_fees", **FEE_ARGS, p_preview=False)
check("BULK: running fees again creates nothing new",
      st == 200 and body.get("created") == 0 and body.get("skipped_existing") == n_households
      and fees_of() == n_households, (st, body))
st, body = rpc("generate_yearly_fees", **{**FEE_ARGS, "p_amount": 0}, p_preview=True)
check("BULK: a fee amount of 0 is refused", st >= 400, (st, body))

# a fee billed only to a household is visible to its head (and nobody else)
HF1 = first(call("POST", "/rest/v1/annual_fees", A, prefer=R, body={
    "household_id": H1, "fee_name": f"Bulk fee {TAG}", "fiscal_year": 2031,
    "amount": 5, "currency": "USD"})[1]).get("id")
HF2 = first(call("POST", "/rest/v1/annual_fees", A, prefer=R, body={
    "household_id": H2, "fee_name": f"Bulk fee {TAG}", "fiscal_year": 2031,
    "amount": 5, "currency": "USD"})[1]).get("id")
st, rows = call("GET", f"/rest/v1/annual_fees?id=eq.{HF1}", tok["citizen"])
check("HOUSEHOLD: the head sees a fee billed only to the household",
      st == 200 and len(rows) == 1, (st, rows))
st, rows = call("GET", f"/rest/v1/annual_fees?id=eq.{HF2}", tok["citizen"])
check("HOUSEHOLD: a fee of a household the citizen does not head stays hidden",
      st == 200 and rows == [], (st, rows))
st, rows = call("GET", f"/rest/v1/annual_fees?id=eq.{HF1}", tok["frozen_citizen"])
check("HOUSEHOLD: other (frozen) accounts do not see it", st == 200 and rows == [], (st, rows))
st, rows = call("GET", f"/rest/v1/annual_fees?id=eq.{HF1}")
check("HOUSEHOLD: guests do not see it", not rows, (st, rows))
st, body = call("POST", "/rest/v1/rpc/my_household_ids", body={})
check("HOUSEHOLD: guests cannot call my_household_ids", st >= 400, (st, body))

# Overview totals counted in the database (21_overview_summary.sql)
st, body = call("POST", "/rest/v1/rpc/overview_owed", tok["admin"], body={})
check("OVERVIEW: admin gets money still owed per currency",
      st == 200 and isinstance(body, list)
      and all(set(x) == {"currency", "amount"} for x in body), (st, body))
st, body = call("POST", "/rest/v1/rpc/overview_activity", tok["admin"],
                body={"p_from": "2026-01-01", "p_utc_offset_minutes": 120})
check("OVERVIEW: admin gets complaints / transactions per month and by status",
      st == 200 and isinstance(body, dict) and set(body) == {
          "complaints_by_month", "transactions_by_month", "complaints_by_status"},
      (st, body))
for who in ("citizen", "frozen_citizen"):
    st, body = call("POST", "/rest/v1/rpc/overview_owed", tok[who], body={})
    check(f"OVERVIEW: {who} cannot read money still owed", st >= 400, (st, body))
    st, body = call("POST", "/rest/v1/rpc/overview_activity", tok[who],
                    body={"p_from": "2026-01-01"})
    check(f"OVERVIEW: {who} cannot read the activity counts", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/overview_owed", body={})
check("OVERVIEW: guests cannot read money still owed", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/overview_activity", body={"p_from": "2026-01-01"})
check("OVERVIEW: guests cannot read the activity counts", st >= 400, (st, body))

# monthly fees (19_monthly_fees.sql)
MON = dict(p_fee_name=FEE, p_year=2027, p_amount=10, p_currency="USD", p_target="households")
month_of = lambda m: int(sql(f"select count(*) from public.annual_fees where fee_name = '{FEE}' "
                             f"and fiscal_year = 2027 and fee_month = {m}")[1])
st, body = rpc("generate_monthly_fees", tok["citizen"], **MON, p_month=1, p_preview=False)
check("MONTHLY: a citizen cannot generate monthly fees", st >= 400 and month_of(1) == 0, (st, body))
st, body = rpc("generate_monthly_fees", **MON, p_month=1, p_preview=True)
check("MONTHLY: preview counts every household and writes nothing",
      st == 200 and body.get("created") == n_households and month_of(1) == 0, (st, body))
st, body = rpc("generate_monthly_fees", **MON, p_month=1, p_preview=False)
check("MONTHLY: one fee per household for January, next to the yearly fee of the same name",
      st == 200 and body.get("created") == n_households and month_of(1) == n_households, (st, body))
m1 = first(call("GET", f"/rest/v1/annual_fees?household_id=eq.{H1}&fee_month=eq.1&fiscal_year=eq.2027",
                apikey=SERVICE)[1])
check("MONTHLY: billed to the household head, due on the last day of the month, unpaid",
      m1.get("citizen_id") == ME and m1.get("due_date") == "2027-01-31" and m1.get("status") == "unpaid"
      and num(m1.get("amount")) == 10, m1)
st, body = rpc("generate_monthly_fees", **MON, p_month=1, p_preview=False)
check("MONTHLY: running January again creates nothing new",
      st == 200 and body.get("created") == 0 and month_of(1) == n_households, (st, body))
st, body = rpc("generate_monthly_fees", **MON, p_month=2, p_preview=False)
check("MONTHLY: February gets its own fees", st == 200 and month_of(2) == n_households, (st, body))
st, body = rpc("generate_yearly_fees", **FEE_ARGS, p_preview=True)
check("MONTHLY: monthly fees do not count as the yearly fee (yearly still 'already exists' only for yearly)",
      st == 200 and body.get("created") == 0 and body.get("skipped_existing") == n_households, (st, body))
st, body = rpc("generate_monthly_fees", **MON, p_month=13, p_preview=True)
check("MONTHLY: month 13 is refused", st >= 400, (st, body))
st, body = call("PATCH", f"/rest/v1/annual_fees?id=eq.{m1.get('id')}", A, body={"fee_month": 14})
check("MONTHLY: a fee month outside 1-12 is refused by the database", st >= 400, (st, body))

# rent: active contracts only, one bill per contract and month
RC2 = first(call("POST", "/rest/v1/rental_contracts", A, prefer=R, body={
    "contract_number": f"T{TAG}-R2", "tenant_id": OTHER, "start_date": "2027-01-01",
    "end_date": "2027-12-31", "monthly_rent": 150, "currency": "USD", "payment_day": 10})[1])
call("POST", "/rest/v1/rental_contracts", A, body={
    "contract_number": f"T{TAG}-R3", "tenant_id": OTHER, "start_date": "2027-01-01",
    "end_date": "2027-12-31", "monthly_rent": 99, "currency": "USD", "status": "terminated"})
call("POST", "/rest/v1/rental_contracts", A, body={
    "contract_number": f"T{TAG}-R4", "tenant_id": OTHER, "start_date": "2025-01-01",
    "end_date": "2025-12-31", "monthly_rent": 99, "currency": "USD"})
code, n_rent = sql("select count(*) from public.rental_contracts where status = 'active' "
                   "and start_date <= '2027-03-31' and end_date >= '2027-03-01'")
n_rent = int(n_rent)
march = lambda: int(sql("select count(*) from public.invoices where rental_contract_id is not null "
                        "and status <> 'cancelled' and due_date between '2027-03-01' and '2027-03-31'")[1])
before = march()
st, body = rpc("generate_rent_bills", p_month="2027-03-15", p_preview=True)
check("BULK: rent preview counts active contracts of that month only, writes nothing",
      st == 200 and body.get("created") == n_rent - before and march() == before, (st, body, n_rent))
st, body = rpc("generate_rent_bills", p_month="2027-03-15", p_preview=False)
b2 = first(call("GET", f"/rest/v1/invoices?rental_contract_id=eq.{RC2.get('id')}", apikey=SERVICE)[1])
check("BULK: rent bills generated (tenant, payment day, amount from the contract)",
      st == 200 and march() == n_rent and b2.get("citizen_id") == OTHER
      and b2.get("due_date") == "2027-03-10" and num(b2.get("total_amount")) == 150, (st, body, b2))
st, body = rpc("generate_rent_bills", p_month="2027-03-01", p_preview=False)
check("BULK: running rent again creates nothing new",
      st == 200 and body.get("created") == 0 and march() == n_rent, (st, body))
st, body = rpc("generate_rent_bills", tok["citizen"], p_month="2027-04-01", p_preview=False)
check("BULK: a citizen cannot generate rent bills", st >= 400, (st, body))

# salaries: every ACTIVE employee with a salary (an app account is not needed)
emps = call("POST", "/rest/v1/employees", A, prefer=R, body=[
    {"employee_number": f"T{TAG}-E1", "full_name": "Linked Employee", "profile_id": ids["newbie"],
     "salary": 500, "currency": "USD", "status": "active"},
    {"employee_number": f"T{TAG}-E2", "full_name": "No Account Employee", "profile_id": None,
     "salary": 400, "currency": "USD", "status": "active"},
    {"employee_number": f"T{TAG}-E3", "full_name": "Left Employee", "profile_id": None,
     "salary": 300, "currency": "USD", "status": "terminated"},
    {"employee_number": f"T{TAG}-E4", "full_name": "No Salary Employee", "profile_id": None,
     "salary": None, "currency": "USD", "status": "active"}])[1]
E = {e["employee_number"][-2:]: e["id"] for e in emps} if isinstance(emps, list) else {}
sal = lambda emp: first(call("GET", f"/rest/v1/monthly_salaries?employee_ref=eq.{emp}"
                             "&salary_year=eq.2091&salary_month=eq.5", apikey=SERVICE)[1])
st, body = rpc("generate_monthly_salaries", p_year=2091, p_month=5, p_preview=True)
check("BULK: salary preview lists employees without a salary, writes nothing",
      st == 200 and body.get("skipped", 0) >= 1 and not sal(E.get("E2"))
      and any("No Salary Employee" in n for n in body.get("notes", [])), (st, body))
st, body = rpc("generate_monthly_salaries", p_year=2091, p_month=5, p_preview=False)
s2 = sal(E.get("E2"))
check("BULK: an employee WITHOUT an app account gets a salary (from the employee's salary)",
      st == 200 and num(s2.get("base_salary")) == 400 and num(s2.get("net_salary")) == 400
      and s2.get("payment_status") == "pending" and s2.get("employee_id") is None, (st, body, s2))
check("BULK: an employee with an app account gets a salary too",
      num(sal(E.get("E1")).get("base_salary")) == 500, sal(E.get("E1")))
check("BULK: a terminated employee gets no salary", not sal(E.get("E3")), sal(E.get("E3")))
st, body = rpc("generate_monthly_salaries", p_year=2091, p_month=5, p_preview=False)
check("BULK: running salaries again creates nothing new",
      st == 200 and body.get("created") == 0 and body.get("skipped_existing") >= 2, (st, body))
st, body = call("POST", "/rest/v1/monthly_salaries", A, body={
    "employee_ref": E.get("E2"), "salary_year": 2091, "salary_month": 5, "base_salary": 1})
check("BULK: one salary row per employee and month (also by hand)", st == 409, (st, body))
st, body = rpc("generate_monthly_salaries", tok["citizen"], p_year=2091, p_month=6, p_preview=False)
check("BULK: a citizen cannot generate salaries", st >= 400, (st, body))

# --- staff assignments point to employees (18_staff_links.sql)
st, rows = call("POST", "/rest/v1/tasks", A, prefer=R, body={
    "title": f"T{TAG}-task", "assigned_employee": E.get("E4"), "priority": "high"})
TK = first(rows).get("id")
check("STAFF: a task can be assigned to an employee without an app account",
      st == 201 and first(rows).get("assigned_employee") == E.get("E4"), (st, rows))
call("DELETE", f"/rest/v1/employees?id=eq.{E.get('E4')}", A)
t = first(call("GET", f"/rest/v1/tasks?id=eq.{TK}", apikey=SERVICE)[1])
check("STAFF: deleting the employee keeps the task, without the link",
      t.get("id") == TK and t.get("assigned_employee") is None, t)

# ======================================================================
# PART 2f - complaint and transaction workflows (17_request_workflows.sql)
# ======================================================================
def history(record_id, token=A):
    return call("GET", f"/rest/v1/status_history?record_id=eq.{record_id}&order=id", token)


def patch(table, rid, **body):
    return call("PATCH", f"/rest/v1/{table}?id=eq.{rid}", A, prefer=R, body=body)


C = first(call("POST", "/rest/v1/complaints", A, prefer=R, body={
    "citizen_id": ME, "title": f"WF {TAG} street light", "description": "Broken light"})[1])
CID = C.get("id")
st, rows = patch("complaints", CID, status="reviewing")
check("FLOW: complaint goes from pending to reviewing", st == 200 and first(rows).get("status") == "reviewing", (st, rows))
st, body = patch("complaints", CID, status="resolved")
check("FLOW: resolving a complaint needs an answer to the citizen", st >= 400, (st, body))
st, rows = patch("complaints", CID, status="resolved", resolution="The light was repaired.")
c = first(rows)
check("FLOW: resolved with an answer; resolved_at set by the database",
      st == 200 and c.get("status") == "resolved" and c.get("resolved_at"), (st, rows))
st, rows = patch("complaints", CID, status="in_progress")
c = first(rows)
check("FLOW: reopening clears resolved_at and the old answer",
      st == 200 and c.get("resolved_at") is None and c.get("resolution") is None, (st, rows))
st, body = patch("complaints", CID, status="rejected")
check("FLOW: rejecting a complaint needs a reason", st >= 400, (st, body))
st, h = history(CID)
check("FLOW: every complaint status change is in the history (with the answer)",
      st == 200 and [x["new_status"] for x in h] == ["pending", "reviewing", "resolved", "in_progress"]
      and h[2].get("note") == "The light was repaired." and h[1].get("changed_by") == ids["admin"], (st, h))

T = first(call("POST", "/rest/v1/citizen_transactions", A, prefer=R, body={
    "transaction_number": f"T{TAG}-TR1", "citizen_id": ME, "transaction_type": "certificate",
    "title": "Residence certificate"})[1])
TID = T.get("id")
st, body = patch("citizen_transactions", TID, status="completed")
check("FLOW: a transaction cannot be completed before it is approved", st >= 400, (st, body))
patch("citizen_transactions", TID, status="processing")
st, rows = patch("citizen_transactions", TID, status="approved", status_note="Ready at the counter")
check("FLOW: approved with a note for the citizen",
      st == 200 and first(rows).get("status_note") == "Ready at the counter", (st, rows))
st, rows = patch("citizen_transactions", TID, status="completed")
t = first(rows)
check("FLOW: completed after approval; completed_at set, the old note cleared",
      st == 200 and t.get("completed_at") and t.get("status_note") is None, (st, rows))
T2 = first(call("POST", "/rest/v1/citizen_transactions", A, prefer=R, body={
    "transaction_number": f"T{TAG}-TR2", "citizen_id": ME, "transaction_type": "permit",
    "title": "Building permit"})[1]).get("id")
st, body = patch("citizen_transactions", T2, status="rejected")
check("FLOW: rejecting a transaction needs a reason", st >= 400, (st, body))
st, rows = patch("citizen_transactions", T2, status="rejected", status_note="Missing land registry paper")
check("FLOW: rejected with a reason", st == 200 and first(rows).get("status") == "rejected", (st, rows))
st, h = history(TID)
check("FLOW: every transaction status change is in the history",
      st == 200 and [x["new_status"] for x in h] == ["pending", "processing", "approved", "completed"]
      and h[2].get("note") == "Ready at the counter", (st, h))

st, h = history(TID, tok["citizen"])
check("FLOW: citizens cannot read the history", st == 200 and h == [], (st, h))
st, body = call("POST", "/rest/v1/status_history", A, body={
    "table_name": "complaints", "record_id": CID, "new_status": "resolved"})
check("FLOW: nobody can write the history by hand (not even the admin)", st >= 400, (st, body))
st, body = call("DELETE", f"/rest/v1/status_history?record_id=eq.{CID}", A)
st2, h = history(CID)
check("FLOW: nobody can delete the history", len(h) == 4, (st, len(h)))

# --- suggestions
SG = first(call("POST", "/rest/v1/citizen_suggestions", A, prefer=R, body={
    "citizen_id": ME, "title": f"WF {TAG} benches", "description": "More benches"})[1]).get("id")
st, rows = patch("citizen_suggestions", SG, status="reviewing")
check("FLOW: suggestion goes from open to reviewing; updated_at kept up to date",
      st == 200 and first(rows).get("status") == "reviewing" and first(rows).get("updated_at"), (st, rows))
st, body = patch("citizen_suggestions", SG, status="implemented")
check("FLOW: a suggestion cannot be implemented before it is accepted", st >= 400, (st, body))
st, body = patch("citizen_suggestions", SG, status="rejected")
check("FLOW: rejecting a suggestion needs a response", st >= 400, (st, body))
st, rows = patch("citizen_suggestions", SG, status="rejected", admin_response="No budget this year.")
check("FLOW: rejected with a response", st == 200 and first(rows).get("status") == "rejected", (st, rows))
st, rows = patch("citizen_suggestions", SG, status="reviewing")
check("FLOW: reopening a rejected suggestion clears the old response",
      st == 200 and first(rows).get("admin_response") is None, (st, rows))
patch("citizen_suggestions", SG, status="accepted", admin_response="Planned for spring.")
st, rows = patch("citizen_suggestions", SG, status="implemented")
check("FLOW: implemented after acceptance keeps the response",
      st == 200 and first(rows).get("admin_response") == "Planned for spring.", (st, rows))
st, h = history(SG)
check("FLOW: suggestion history with the responses",
      st == 200 and [x["new_status"] for x in h] == ["open", "reviewing", "rejected", "reviewing",
                                                      "accepted", "implemented"]
      and h[2].get("note") == "No budget this year.", (st, h))

# --- appointments
AP = first(call("POST", "/rest/v1/pen_appointments", A, prefer=R, body={
    "citizen_id": ME, "subject": f"WF {TAG} permit meeting",
    "appointment_date": time.strftime("%Y-%m-%d"), "appointment_time": "10:00"})[1]).get("id")
FUT = first(call("POST", "/rest/v1/pen_appointments", A, prefer=R, body={
    "citizen_id": ME, "subject": f"WF {TAG} future meeting",
    "appointment_date": "2099-01-01", "appointment_time": "09:00"})[1]).get("id")
st, body = patch("pen_appointments", AP, status="completed")
check("FLOW: an appointment cannot be completed before it is confirmed", st >= 400, (st, body))
st, rows = patch("pen_appointments", AP, status="confirmed")
check("FLOW: appointment confirmed", st == 200 and first(rows).get("status") == "confirmed", (st, rows))
st, rows = patch("pen_appointments", AP, status="completed")
check("FLOW: today's confirmed appointment can be completed",
      st == 200 and first(rows).get("status") == "completed", (st, rows))
patch("pen_appointments", FUT, status="confirmed")
st, body = patch("pen_appointments", FUT, status="completed")
check("FLOW: a future appointment cannot be completed yet", st >= 400, (st, body))
st, body = patch("pen_appointments", FUT, status="cancelled")
check("FLOW: cancelling an appointment needs a reason", st >= 400, (st, body))
st, rows = patch("pen_appointments", FUT, status="cancelled", status_note="The engineer is away.")
check("FLOW: cancelled with a reason", st == 200 and first(rows).get("status") == "cancelled", (st, rows))
st, h = history(FUT)
check("FLOW: appointment history with the reason",
      st == 200 and [x["new_status"] for x in h] == ["pending", "confirmed", "cancelled"]
      and h[2].get("note") == "The engineer is away.", (st, h))

# ======================================================================
# PART 3 - one administrator (11_single_admin.sql)
# ======================================================================
st, body = service_patch_profile(ids["newbie"], role="admin")
check("a second admin cannot be created (even by the server)",
      st >= 400 and profile(ids["newbie"]).get("role") == "user", (st, body))
st, body = service_patch_profile(ids["admin"], role="user")
check("the admin cannot be demoted (even by the server)", st >= 400, (st, body))
st, body = service_patch_profile(ids["admin"], is_active=False)
check("the admin cannot be frozen (even by the server)", st >= 400, (st, body))
st, body = call("PUT", f"/auth/v1/admin/users/{ids['admin']}", apikey=SERVICE,
                body={"ban_duration": "876000h"})
check("the admin's login cannot be banned", st >= 400 and login(PHONES["admin"]), (st, body))
st, body = call("DELETE", f"/auth/v1/admin/users/{ids['admin']}", apikey=SERVICE)
check("the admin account cannot be deleted", st >= 400 and profile(ids["admin"]).get("role") == "admin",
      (st, body))
st, body = call("POST", "/auth/v1/signup", body={"email": "71000001@app.local", "password": PW})
code, out = sql("select count(*) from auth.users where email = '71000001@app.local'")
check("public self-registration is refused", st >= 400 and out == "0", (st, body, out))
st, body = call("POST", "/rest/v1/rpc/recover_admin_password", apikey=SERVICE,
                body={"p_new_password": "Hacked-12345"})
check("admin password recovery cannot be called from the API (even server)", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/allow_account_creation", tok["admin"],
                body={"p_email": "71000002@app.local"})
check("apps cannot pre-approve sign-ups", st >= 400, (st, body))

st, rows = call("POST", "/rest/v1/citizens", tok["admin"], prefer=R, body={
    "full_name": "Admin As Resident", "profile_id": ids["admin"]})
admin_cit = first(rows)
st, rows = call("PATCH", f"/rest/v1/citizens?id=eq.{admin_cit.get('id')}", tok["admin"], prefer=R,
                body={"archived_at": "2026-11-30T10:00:00Z"})
check("archiving the ADMIN's own citizen record archives it but never freezes the admin",
      st == 200 and first(rows).get("archived_at") and profile(ids["admin"]).get("is_active") is True
      and login(PHONES["admin"]) is not None, (st, rows))
sql(f"update public.citizens set profile_id = null where id = '{admin_cit.get('id')}'")

# admin password recovery from the SQL Editor
code, out = sql("select public.recover_admin_password('Recovered-123');")
check("SQL Editor: admin password recovery works", code == 0, out)
check("old admin password no longer works", login(PHONES["admin"]) is None)
rec_tok = login(PHONES["admin"], "Recovered-123")
check("admin logs in with the recovery password and must change it",
      rec_tok and profile(ids["admin"]).get("must_change_password") is True)
st, body = call("POST", "/rest/v1/rpc/mark_password_changed", rec_tok, body={})
check("admin flag cannot be cleared before changing the password", st >= 400, (st, body))
st, _ = call("PUT", "/auth/v1/user", rec_tok, body={"password": PW})
st2, _ = call("POST", "/rest/v1/rpc/mark_password_changed", rec_tok, body={})
check("admin changes password -> flag cleared",
      st == 200 and st2 in (200, 204) and profile(ids["admin"]).get("must_change_password") is False,
      (st, st2))
tok["admin"] = login(PHONES["admin"])

# ======================================================================
# PART 4 - the real admin-users Edge Function
#          (accounts are only created FOR a citizen record)
# ======================================================================
def new_citizen(name, phone=None, **extra):
    st, rows = call("POST", "/rest/v1/citizens", tok["admin"], prefer=R,
                    body={"full_name": name, "phone": phone, **extra})
    assert st == 201, (st, rows)
    return first(rows)


def linked_profile(citizen_id):
    c = first(call("GET", f"/rest/v1/citizens?id=eq.{citizen_id}", apikey=SERVICE)[1])
    return c.get("profile_id")


nour_c = new_citizen("Nour Ali", "71 000 010")
st, body = fn(None, action="create_for_citizen", citizen_id=nour_c["id"], password="Temp-123")
check("EDGE: guest is refused", st == 401, (st, body))
st, body = fn(tok["citizen"], action="create_for_citizen", citizen_id=nour_c["id"], password="Temp-123")
check("EDGE: a normal user is refused", st == 403, (st, body))
for old_action in ("create", "bulk_create"):
    st, body = fn(tok["admin"], action=old_action, full_name="X", phone="71000019",
                  password="Temp-123", rows=[{"full_name": "X", "phone": "71000019", "password": "Temp-123"}])
    check(f"EDGE: old action '{old_action}' (account without citizen) no longer exists",
          st == 400 and "Unknown action" in str(body), (st, body))

st, body = fn(tok["admin"], action="create_for_citizen", citizen_id=nour_c["id"],
              password="Temp-123", role="admin")
nour = body.get("user_id") if isinstance(body, dict) else None
p = profile(nour) if nour else {}
check("EDGE: admin creates an account for a citizen", st == 200 and nour, (st, body))
check("EDGE: the account is a normal user (role cannot be forced), linked, temporary password",
      p.get("role") == "user" and p.get("must_change_password") is True
      and p.get("phone") == "71000010" and linked_profile(nour_c["id"]) == nour, p)
nour_tok = login("71000010", "Temp-123")
check("EDGE: the new user can log in", nour_tok is not None)
st, body = call("POST", "/rest/v1/rpc/mark_password_changed", nour_tok, body={})
check("EDGE: first-login password change is mandatory (flag stays)", st >= 400, (st, body))

other_c = new_citizen("Nour Copy", "71000010")
st, body = fn(tok["admin"], action="create_for_citizen", citizen_id=other_c["id"], password="Temp-123")
check("EDGE: phone already used by another account is refused, citizen stays unlinked",
      st == 400 and "already" in str(body) and linked_profile(other_c["id"]) is None, (st, body))

st, body = fn(tok["admin"], action="update", user_id=nour, full_name="Nour A.",
              phone="71000014", role="admin")
check("EDGE: roles cannot be changed", st == 400, (st, body))
st, body = fn(tok["admin"], action="update", user_id=nour, full_name="Nour A.", phone="71000014")
check("EDGE: update name + phone (username) works",
      st == 200 and login("71000014", "Temp-123") is not None, (st, body))

st, body = fn(tok["admin"], action="set_active", user_id=ids["admin"], is_active=False)
check("EDGE: the administrator cannot be frozen", st == 400, (st, body))
st, body = fn(tok["admin"], action="set_active", user_id=nour, is_active=False)
check("EDGE: freeze a user -> cannot log in",
      st == 200 and login("71000014", "Temp-123") is None, (st, body))
st, body = fn(tok["admin"], action="set_active", user_id=nour, is_active=True)
check("EDGE: unfreeze -> can log in again",
      st == 200 and login("71000014", "Temp-123") is not None, (st, body))

st, body = fn(tok["admin"], action="reset_password", user_id=ids["newbie"], password="Reset-123")
check("EDGE: reset password -> temporary password + must change",
      st == 200 and login(PHONES["newbie"], "Reset-123") is not None
      and profile(ids["newbie"]).get("must_change_password") is True, (st, body))
st, body = fn(tok["admin"], action="reset_password", user_id=ids["admin"], password="Reset-123")
check("EDGE: admin cannot reset own password here (use Change password)", st == 400, (st, body))

# create_for_citizen
st, rows = call("POST", "/rest/v1/citizens", tok["admin"], prefer=R,
                body={"full_name": "Hadi Saleh", "phone": "71 000 020", "national_id": "888"})
hadi = first(rows)
st, body = fn(tok["admin"], action="create_for_citizen", citizen_id=hadi.get("id"), password="Temp-123")
hadi_uid = body.get("user_id") if isinstance(body, dict) else None
c = first(call("GET", f"/rest/v1/citizens?id=eq.{hadi.get('id')}", apikey=SERVICE)[1])
check("EDGE: create app account for a citizen (phone taken from the record)",
      st == 200 and c.get("profile_id") == hadi_uid and profile(hadi_uid).get("phone") == "71000020",
      (st, body))
check("EDGE: the citizen's record shows who linked it (updated_by = admin)",
      c.get("updated_by") == ids["admin"], c.get("updated_by"))
check("EDGE: the account starts with a mandatory password change",
      profile(hadi_uid).get("must_change_password") is True)
h_tok = login("71000020", "Temp-123")
st, mine = call("POST", "/rest/v1/rpc/my_citizen_record", h_tok, body={})
check("EDGE: before the password change the citizen sees no record", st == 200 and mine == [], mine)
st, body = call("POST", "/rest/v1/complaints", h_tok, body={
    "citizen_id": hadi.get("id"), "title": "x", "description": "x"})
check("SUBMIT: before the password change the citizen cannot submit", st in (401, 403), (st, body))
call("PUT", "/auth/v1/user", h_tok, body={"password": "Hadi-New-987"})
call("POST", "/rest/v1/rpc/mark_password_changed", h_tok, body={})
st, mine = call("POST", "/rest/v1/rpc/my_citizen_record", h_tok, body={})
check("EDGE: after the password change the citizen sees their record",
      st == 200 and len(mine) == 1 and mine[0]["id"] == hadi.get("id"), (st, mine))
st, body = fn(tok["admin"], action="create_for_citizen", citizen_id=hadi.get("id"), password="Temp-123")
check("EDGE: a citizen cannot get a second account", st == 400, (st, body))
st, rows = call("POST", "/rest/v1/citizens", tok["admin"], prefer=R, body={
    "full_name": "Old Record", "phone": "71000021", "archived_at": "2026-01-01T00:00:00Z"})
st, body = fn(tok["admin"], action="create_for_citizen", citizen_id=first(rows).get("id"),
              password="Temp-123")
check("EDGE: archived citizens cannot get an account", st == 400, (st, body))

# bulk_create_for_citizens (used by "Import citizens")
b1 = new_citizen("Bulk One", "71000040")
b2 = new_citizen("Bulk Two", "71000041")
b3 = new_citizen("Bulk Same Phone", "71000040")
b4 = new_citizen("Bulk Archived", "71000042", archived_at="2026-01-01T00:00:00Z")
st, body = fn(tok["admin"], action="bulk_create_for_citizens", items=[
    {"citizen_id": b1["id"], "phone": "71000040", "password": "Temp-123"},
    {"citizen_id": b2["id"], "phone": "71000041", "password": "Temp-123"},
    {"citizen_id": b3["id"], "phone": "71000040", "password": "Temp-123"},
    {"citizen_id": b4["id"], "phone": "71000042", "password": "Temp-123"},
    {"citizen_id": hadi.get("id"), "phone": "71000043", "password": "Temp-123"},
])
res = {r["citizen_id"]: r for r in (body.get("results", []) if isinstance(body, dict) else [])}
check("EDGE BULK: valid citizens get linked accounts",
      st == 200 and res.get(b1["id"], {}).get("ok") and res.get(b2["id"], {}).get("ok")
      and linked_profile(b1["id"]) and linked_profile(b2["id"]), (st, body))
check("EDGE BULK: duplicate phone in the batch fails only that row",
      res.get(b3["id"], {}).get("ok") is False and linked_profile(b3["id"]) is None, res.get(b3["id"]))
check("EDGE BULK: archived citizen fails only that row",
      res.get(b4["id"], {}).get("ok") is False and linked_profile(b4["id"]) is None, res.get(b4["id"]))
check("EDGE BULK: citizen that already has an account fails only that row",
      res.get(hadi.get("id"), {}).get("ok") is False and linked_profile(hadi.get("id")) == hadi_uid,
      res.get(hadi.get("id")))
check("EDGE BULK: new accounts must change the password",
      profile(linked_profile(b1["id"]) or nour).get("must_change_password") is True)
st, body = fn(tok["citizen"], action="bulk_create_for_citizens",
              items=[{"citizen_id": b3["id"], "password": "Temp-123"}])
check("EDGE BULK: a normal user is refused", st == 403, (st, body))

# ======================================================================
# PART 5 - a frozen administrator (only possible with the SQL override)
# ======================================================================
code, out = sql(OVERRIDE.format(
    f"update public.profiles set is_active = false where id = '{ids['admin']}';"))
frozen_tok = tok["admin"]  # token issued before freezing, still valid
st, rows = call("GET", "/rest/v1/citizens", frozen_tok)
check("FROZEN admin (valid token) sees no citizens", st == 200 and rows == [], (st, rows))
st, _ = call("POST", "/rest/v1/citizens", frozen_tok, body={"full_name": "x"})
check("FROZEN admin cannot add", st in (401, 403), st)
st, body = upload(frozen_tok, "private-files", "tests/frozen.pdf", PDF, "application/pdf")
check("FILES: a FROZEN admin cannot upload", st >= 400, (st, body))
st, n = fetch("/storage/v1/object/authenticated/private-files/tests/contract.pdf", frozen_tok)
check("FILES: a FROZEN admin cannot read private files", st >= 400, st)
st, body = call("PATCH", f"/rest/v1/profiles?id=eq.{ids['admin']}", frozen_tok, prefer=R,
                body={"is_active": True})
check("REGRESSION: frozen admin cannot re-activate own account",
      st >= 400 and profile(ids["admin"]).get("is_active") is False, (st, body))
st, rows = call("PATCH", f"/rest/v1/profiles?id=eq.{ids['citizen']}", frozen_tok, prefer=R,
                body={"is_active": False})
check("FROZEN admin cannot freeze others",
      (st >= 400 or rows == []) and profile(ids["citizen"]).get("is_active") is True, (st, rows))
st, body = call("POST", "/rest/v1/rpc/admin_reset_device", frozen_tok, body={"p_user_id": ids["citizen"]})
check("FROZEN admin cannot reset devices", st >= 400, (st, body))
st, body = fn(frozen_tok, action="create", full_name="X", phone="71000030", password="Temp-123")
check("EDGE: FROZEN admin is refused by the Edge Function", st == 403, (st, body))
sql(OVERRIDE.format(f"update public.profiles set is_active = true where id = '{ids['admin']}';"))

# ---------------------------------------------------------------- account requests (22)
# A son signs up on his FATHER's phone with his own details: the admin must
# see the warning, and nothing may be linked or changed without the admin.
AD = tok["admin"]
REQ_URL = "/rest/v1/account_requests"
pend_id = create_user("70000008")
service_patch_profile(pend_id, awaiting_approval=True)
ptok = login("70000008")
other_id = create_user("70000009")
service_patch_profile(other_id, awaiting_approval=True)
otok = login("70000009")

st, body = call("POST", "/rest/v1/rpc/is_ready_user", ptok, body={})
check("REQ: an account waiting for approval is not a ready user", st == 200 and body is False, (st, body))
st, rows = call("PATCH", f"/rest/v1/profiles?id=eq.{pend_id}", ptok, prefer=R,
                body={"awaiting_approval": False})
check("REQ: the person cannot approve himself",
      profile(pend_id).get("awaiting_approval") is True, (st, rows))

father = new_citizen(f"Req Father {TAG}", "70 000 008", national_id=f"RF{TAG}")
st, rows = call("POST", REQ_URL, ptok, prefer=R, body={
    "full_name": f"  Req Son {TAG} ", "father_name": f"Req Father {TAG}",
    "national_id": f"rs {TAG}", "phone": "99999999",
    "status": "approved", "citizen_id": father["id"]})
req = first(rows)
check("REQ: the person sends his request (waiting for review)",
      st == 201 and req.get("status") == "pending", (st, rows))
check("REQ: the phone comes from the verified account, not from what he typed",
      req.get("phone") == "96170000008", req)
check("REQ: he cannot link himself to a citizen", req.get("citizen_id") is None, req)
check("REQ: national ID and name are cleaned",
      req.get("national_id") == f"RS{TAG}" and req.get("full_name") == f"Req Son {TAG}", req)
st, body = call("POST", REQ_URL, ptok, body={"full_name": "Second try"})
check("REQ: only one request per account", st >= 400, (st, body))
st, body = call("POST", REQ_URL, tok["newbie"], body={"full_name": "Not needed"})
check("REQ: a normal account cannot send a request", st >= 400, (st, body))
st, body = call("POST", REQ_URL, AD, body={"full_name": "Admin"})
check("REQ: the admin cannot send a request", st >= 400, (st, body))

st, rows = call("GET", f"{REQ_URL}?id=eq.{req.get('id')}", ptok)
check("REQ: the person reads his own request", st == 200 and len(rows) == 1, (st, rows))
st, rows = call("GET", f"{REQ_URL}?id=eq.{req.get('id')}", otok)
check("REQ: another person cannot read it", st == 200 and rows == [], (st, rows))
st, rows = call("GET", f"{REQ_URL}?id=eq.{req.get('id')}", tok["newbie"])
check("REQ: a normal account cannot read it", st == 200 and rows == [], (st, rows))
st, rows = call("GET", f"{REQ_URL}?id=eq.{req.get('id')}")
check("REQ: guests cannot read it", st >= 400 or rows == [], (st, rows))
st, rows = call("GET", f"{REQ_URL}?id=eq.{req.get('id')}", AD)
check("REQ: the admin reads it", st == 200 and len(rows) == 1, (st, rows))

st, rows = call("PATCH", f"{REQ_URL}?id=eq.{req.get('id')}", ptok, prefer=R,
                body={"full_name": "Changed while waiting"})
check("REQ: the person cannot edit while it waits for review",
      rows == [] or st >= 400, (st, rows))
st, rows = call("PATCH", f"{REQ_URL}?id=eq.{req.get('id')}", AD, prefer=R,
                body={"status": "approved", "citizen_id": father["id"]})
check("REQ: the admin cannot approve by editing the row (only with the buttons)",
      (rows == [] or st >= 400)
      and first(call("GET", f"{REQ_URL}?id=eq.{req.get('id')}", AD)[1]).get("status") == "pending",
      (st, rows))

st, rows = call("POST", "/rest/v1/rpc/account_request_matches", AD,
                body={"p_request": req.get("id")})
fm = next((x for x in rows if x.get("citizen_id") == father["id"]), {}) if st == 200 else {}
check("REQ: WARNING - the phone belongs to another citizen (the father)",
      fm.get("same_phone") is True and fm.get("same_national_id") is False, (st, rows))
st, body = call("POST", "/rest/v1/rpc/account_request_matches", ptok, body={"p_request": req.get("id")})
check("REQ: the person cannot search the citizens", st >= 400, (st, body))

RID = req.get("id")
st, body = call("POST", "/rest/v1/rpc/account_request_ask_info", ptok,
                body={"p_request": RID, "p_note": "x"})
check("REQ: the person cannot use the admin buttons", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/account_request_ask_info", AD,
                body={"p_request": RID, "p_note": "  "})
check("REQ: asking for information needs a note", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/account_request_ask_info", AD,
                body={"p_request": RID, "p_note": "Add your date of birth"})
check("REQ: the admin asks for more information", st in (200, 204), (st, body))
st, rows = call("GET", f"{REQ_URL}?id=eq.{RID}", ptok)
check("REQ: the person sees the admin's note",
      first(rows).get("status") == "needs_info"
      and first(rows).get("status_note") == "Add your date of birth", rows)
st, rows = call("PATCH", f"{REQ_URL}?id=eq.{RID}", ptok, prefer=R,
                body={"date_of_birth": "2004-05-06", "phone": "11111111", "status": "approved"})
check("REQ: he completes it and it goes back for review (phone and status not his)",
      st == 200 and first(rows).get("status") == "pending"
      and first(rows).get("date_of_birth") == "2004-05-06"
      and first(rows).get("phone") == "96170000008", (st, rows))

st, body = call("POST", "/rest/v1/rpc/account_request_refuse", AD, body={"p_request": RID, "p_reason": ""})
check("REQ: refusing needs a reason", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/account_request_refuse", AD,
                body={"p_request": RID, "p_reason": "Use your own phone number"})
check("REQ: the admin refuses", st in (200, 204), (st, body))
st, body = call("POST", "/rest/v1/rpc/account_request_link", AD,
                body={"p_request": RID, "p_citizen": father["id"]})
check("REQ: a refused request cannot be linked (re-open first)", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/account_request_reopen", AD, body={"p_request": RID})
check("REQ: the admin re-opens it", st in (200, 204), (st, body))

son = new_citizen(f"Req Son {TAG}", None, national_id=f"RS{TAG}")
arch = new_citizen(f"Req Archived {TAG}", None)
sql(f"update public.citizens set archived_at = now(), archive_reason = 'test' where id = '{arch['id']}'")
st, body = call("POST", "/rest/v1/rpc/account_request_link", AD,
                body={"p_request": RID, "p_citizen": arch["id"]})
check("REQ: an archived citizen cannot be linked", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/account_request_link", AD,
                body={"p_request": RID, "p_citizen": son["id"]})
check("REQ: the admin links the account to the right citizen", st == 200, (st, body))
check("REQ: the citizen record now points to the account", linked_profile(son["id"]) == pend_id)
check("REQ: the account is no longer waiting",
      profile(pend_id).get("awaiting_approval") is False
      and profile(pend_id).get("full_name") == f"Req Son {TAG}", profile(pend_id))
st, body = call("POST", "/rest/v1/rpc/my_citizen_id", ptok, body={})
check("REQ: after approval he is that citizen (sees his own data)",
      st == 200 and body == son["id"], (st, body))
check("REQ: the father's record was not touched",
      linked_profile(father["id"]) is None, father)
st, body = call("POST", "/rest/v1/rpc/account_request_link", AD,
                body={"p_request": RID, "p_citizen": son["id"]})
check("REQ: an approved request cannot be linked twice", st >= 400, (st, body))

st, rows = call("POST", REQ_URL, otok, prefer=R, body={"full_name": f"Req Son {TAG}"})
oreq = first(rows)
st, body = call("POST", "/rest/v1/rpc/account_request_link", AD,
                body={"p_request": oreq.get("id"), "p_citizen": son["id"]})
check("REQ: a citizen that already has an account cannot get a second one",
      st >= 400 and linked_profile(son["id"]) == pend_id, (st, body))
st, rows = call("POST", "/rest/v1/rpc/account_request_matches", AD, body={"p_request": oreq.get("id")})
sm = next((x for x in rows if x.get("citizen_id") == son["id"]), {}) if st == 200 else {}
check("REQ: WARNING - this citizen already has an account", sm.get("has_account") is True, (st, rows))

st, body = call("POST", "/rest/v1/rpc/account_request_unlink", AD, body={"p_request": RID, "p_reason": ""})
check("REQ: unlinking needs a reason", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/account_request_unlink", AD,
                body={"p_request": RID, "p_reason": "Linked by mistake"})
check("REQ: the admin can undo a wrong link",
      st in (200, 204) and linked_profile(son["id"]) is None
      and profile(pend_id).get("awaiting_approval") is True, (st, body))
st, body = call("POST", "/rest/v1/rpc/my_citizen_id", ptok, body={})
check("REQ: after unlinking he sees no personal data again", st == 200 and body is None, (st, body))
code, out = sql(f"select string_agg(coalesce(old_status, '-') || '>' || new_status, ',' order by changed_at, id) "
                f"from public.status_history where record_id = '{RID}'")
check("REQ: every decision is kept in the history",
      "needs_info" in out and "refused" in out and "approved" in out, out)

# tidy up (the accounts themselves are removed by cleanup())
sql(f"delete from public.status_history where table_name = 'account_requests';"
    f"update public.citizens set national_id = null, profile_id = null, archived_at = coalesce(archived_at, now()), "
    f"archive_reason = 'test data' where full_name like 'Req % {TAG}'")

# ---------------------------------------------------------------- account phones (23)
code, out = sql("select count(*) from auth.users where email like '7000____@app.local' "
                "and (phone is distinct from '961' || split_part(email, '@', 1) or phone_confirmed_at is null)")
check("PHONE: every new account gets its phone automatically (961..., confirmed)",
      code == 0 and out == "0", out)
check("PHONE: login with phone + password still works", login(PHONES["admin"]) is not None)

clash = new_citizen(f"Phone Clash {TAG}", None)
st, body = fn(AD, action="create_for_citizen", citizen_id=clash["id"],
              phone="961 70 000 006", password="Temp-1234")
code, out = sql("select count(*) from auth.users where email = '96170000006@app.local'")
check("PHONE: an account for a number that already exists (written differently) is refused",
      st >= 400 and out == "0", (st, body))
check("PHONE: ... with a clear message",
      "already used" in json.dumps(body), body)

st, body = fn(AD, action="update", user_id=ids["newbie"], full_name="Newbie Moved",
              phone="70 000 016")
code, out = sql(f"select phone from auth.users where id = '{ids['newbie']}'")
check("PHONE: changing an account's number also changes its phone",
      st == 200 and out == "96170000016", (st, body, out))
sql(f"update public.citizens set archived_at = now(), archive_reason = 'test data' "
    f"where id = '{clash['id']}'")

# ---------------------------------------------------------------- login with the number in any form (23)
def login_email(phone, token=None):
    return call("POST", "/rest/v1/rpc/login_email", token, body={"p_phone": phone})[1]

forms = ["70000001", "70 000 001", "+961 70 000 001", "0096170000001", "96170000001"]
check("LOGIN: every way of writing a number leads to the same login",
      all(login_email(f) == "70000001@app.local" for f in forms),
      {f: login_email(f) for f in forms})
landline = create_user("03999111")
for typed in ("3999111", "+961 3 999 111", "03 999 111"):
    em = login_email(typed)
    st, t = call("POST", "/auth/v1/token?grant_type=password", body={"email": em, "password": PW})
    check(f"LOGIN: an account made as 03999111 logs in when typed as '{typed}'",
          em == "03999111@app.local" and st == 200, (typed, em, st))
check("LOGIN: a number without an account stays as typed (login then fails normally)",
      login_email("71 234 567") == "71234567@app.local", login_email("71 234 567"))
st, t = call("POST", "/auth/v1/token?grant_type=password",
             body={"email": login_email("70000001"), "password": "wrong-password"})
check("LOGIN: a wrong password is still refused", st >= 400, st)
sql(f"delete from auth.users where id = '{landline}'")
foreign = create_user("37063651699")
code, out = sql(f"select phone from auth.users where id = '{foreign}'")
check("LOGIN: a foreign number (10+ digits) is kept as it is, not given 961", out == "37063651699", out)
check("LOGIN: a foreign number typed with + and spaces finds its account",
      login_email("+370 636 51 699") == "37063651699@app.local", login_email("+370 636 51 699"))
sql(f"delete from auth.users where id = '{foreign}'")

# ---------------------------------------------------------------- login security (audit)
def login_full(phone, password=PW):
    st, t = call("POST", "/auth/v1/token?grant_type=password",
                 body={"email": f"{phone}@app.local", "password": password})
    return t if st == 200 else {}


def refresh(rt):
    return call("POST", "/auth/v1/token?grant_type=refresh_token", body={"refresh_token": rt})[0]


sec_id = create_user("70000017")
s1 = login_full("70000017")
check("SEC: a session can be renewed normally", refresh(s1.get("refresh_token")) == 200, s1.keys())
s1 = login_full("70000017")

# short temporary passwords
short_c = new_citizen(f"Short Pw {TAG}", None)
st, body = fn(AD, action="create_for_citizen", citizen_id=short_c["id"], phone="71 000 077",
              password="Short-1")
check("SEC: a temporary password under 8 characters is refused (new account)",
      st == 400 and "8 characters" in json.dumps(body), (st, body))
st, body = fn(AD, action="reset_password", user_id=sec_id, password="Short-1")
check("SEC: a temporary password under 8 characters is refused (reset)",
      st == 400 and "8 characters" in json.dumps(body), (st, body))

# a reset logs out whoever still uses the old password
st, body = fn(AD, action="reset_password", user_id=sec_id, password="Temp-5678x")
check("SEC: the admin resets a password", st == 200, (st, body))
check("SEC: a session started before the reset can no longer be renewed",
      refresh(s1.get("refresh_token")) >= 400)
check("SEC: the old password no longer works", login_full("70000017") == {})
s2 = login_full("70000017", "Temp-5678x")
check("SEC: the temporary password works", bool(s2.get("access_token")))

# logout ends the session
st, _ = call("POST", "/auth/v1/logout", s2.get("access_token"), body={})
check("SEC: logout succeeds", st in (200, 204), st)
check("SEC: after logout the session cannot be renewed", refresh(s2.get("refresh_token")) >= 400)

# only your own profile
s3 = login_full("70000017", "Temp-5678x")
st, rows = call("GET", "/rest/v1/profiles?select=id,role", s3.get("access_token"))
check("SEC: an account reads only its own profile",
      st == 200 and [r.get("id") for r in rows] == [sec_id], (st, rows))
st, body = call("POST", "/rest/v1/rpc/login_phone_taken", s3.get("access_token"),
                body={"p_phone": "70000001"})
check("SEC: accounts cannot call the server-only phone check", st >= 400, (st, body))

# nobody signs up by himself through the public API (WhatsApp sign-up later)
st, body = call("POST", "/auth/v1/signup", body={"email": "71999999@app.local", "password": PW})
code, out = sql("select count(*) from auth.users where email = '71999999@app.local'")
check("SEC: self sign-up with an email is refused (no account created)",
      st >= 400 and out == "0", (st, body, out))
st, body = call("POST", "/auth/v1/signup", body={"phone": "96171999998", "password": PW})
code, out = sql("select count(*) from auth.users where phone = '96171999998'")
check("SEC: self sign-up with a phone is refused (no account created)",
      st >= 400 and out == "0", (st, body, out))

# forged / broken tokens
forged = ("eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9."
          "eyJzdWIiOiIwMDAwMDAwMC0wMDAwLTAwMDAtMDAwMC0wMDAwMDAwMDAwMDAiLCJyb2xlIjoic2VydmljZV9yb2xlIn0."
          "c2lnbmF0dXJlLW5vdC12YWxpZA")
st, body = call("GET", "/rest/v1/citizens?select=id&limit=1", forged)
check("SEC: a forged token (claims service_role) is refused", st == 401, (st, body))
st, body = fn(forged, action="set_active", user_id=sec_id, is_active=False)
check("SEC: the admin-users function refuses a forged token", st == 401, (st, body))

# the login lookup with odd input
weird = call("POST", "/rest/v1/rpc/login_email", body={"p_phone": "'; drop table profiles; --"})
check("SEC: odd input to the login lookup is harmless",
      weird[0] == 200 and weird[1] is None and profile(ids["admin"]).get("role") == "admin", weird)

sql(f"update public.citizens set archived_at = now(), archive_reason = 'test data' where id = '{short_c['id']}'")

# ---------------------------------------------------------------- account deleted
st, _ = call("DELETE", f"/auth/v1/admin/users/{ids['frozen_citizen']}", apikey=SERVICE)
rows = call("GET", f"/rest/v1/citizens?id=eq.{frozen_cit.get('id')}", apikey=SERVICE)[1]
check("deleting a user's app account keeps the citizen, clears the link",
      st == 200 and first(rows).get("profile_id") is None, (st, rows))

# leave the local database tidy for the next run
sql("update public.citizens set national_id = null, profile_id = null, "
    "archived_at = coalesce(archived_at, now()), archive_reason = 'test data' "
    "where full_name in ('Sara Khalil','sara khalil','Frozen Person','Hadi Saleh','Old Record', "
    "'Nour Ali','Nour Copy','Bulk One','Bulk Two','Bulk Same Phone','Bulk Archived', "
    "'Admin As Resident')")
cleanup()

# ---------------------------------------------------------------- report
passed = sum(1 for ok, *_ in results if ok)
failed = len(results) - passed
for ok, name, detail in results:
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else f"   [{detail}]"))
print(f"\n{passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
