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

sys.stdout.reconfigure(encoding="utf-8")  # Arabic in the details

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
check("SUBMIT: suggestions are NOT open to citizens (only problem reports)",
      st in (401, 403), (st, rows))

st, body = call("POST", "/rest/v1/complaints", tok["citizen"], body={
    "citizen_id": OTHER, "title": "Fake report", "description": "In someone else's name"})
check("SUBMIT: cannot submit in another citizen's name", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/complaints", tok["citizen"], body={
    "title": "No citizen", "description": "No citizen_id given"})
check("SUBMIT: cannot submit without a citizen record", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/complaints", tok["citizen"], body={
    "citizen_id": ME, "title": "Test report", "description": "Some description", "status": "resolved"})
check("SUBMIT: cannot set the status of a complaint", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/complaints", tok["citizen"], body={
    "citizen_id": ME, "title": "Test report", "description": "Some description", "assigned_to": ids["citizen"]})
check("SUBMIT: cannot assign a complaint", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/complaints", tok["citizen"], body={
    "citizen_id": ME, "title": "Test report", "description": "Some description", "resolution": "done"})
check("SUBMIT: cannot write the resolution", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/citizen_suggestions", tok["citizen"], body={
    "citizen_id": ME, "title": "Test report", "description": "Some description", "admin_response": "ok"})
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
    "citizen_id": frozen_cit.get("id"), "title": "Test report", "description": "Some description"})
check("SUBMIT: a FROZEN citizen cannot submit", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/complaints", tok["newbie"], body={
    "citizen_id": ME, "title": "Test report", "description": "Some description"})
check("SUBMIT: an account without a citizen record cannot submit", st in (401, 403), (st, body))
st, body = call("POST", "/rest/v1/complaints", body={
    "citizen_id": ME, "title": "Test report", "description": "Some description"})
check("SUBMIT: a guest cannot submit in a citizen's name", st in (401, 403), (st, body))

# ---- guests report a problem (13_citizen_submissions.sql) ----
GUEST_URL = "/rest/v1/complaints"
gbody = lambda **kw: {"title": "Broken street light", "description": "The lamp near the school is off",
                      "category": "electricity", "from_guest": True, **kw}
st, body = call("POST", GUEST_URL, body=gbody(reporter_phone="+961 71 23 45 67"))
check("GUEST: a guest can report a problem (optional phone)", st == 201, (st, body))
code, out = sql("select from_guest, citizen_id is null, reporter_phone, length(reporter_ip_hash), "
                "reporter_ip_hash like '%.%' from public.complaints where title = 'Broken street light' "
                "order by created_at desc limit 1")
check("GUEST: stored as 'unregistered', no citizen, phone cleaned, IP only scrambled",
      out == "t|t|+96171234567|64|f", out)
st, body = call("POST", GUEST_URL, body=gbody(title="No"))
check("GUEST: a title under 3 characters is refused", st >= 400, (st, body))
st, body = call("POST", GUEST_URL, body=gbody(reporter_phone="12"))
check("GUEST: an invalid phone is refused", st >= 400, (st, body))
st, body = call("POST", GUEST_URL, body=gbody(status="resolved"))
check("GUEST: a guest cannot set the status", st >= 400, (st, body))
st, body = call("POST", GUEST_URL, body=gbody(resolution="done"))
check("GUEST: a guest cannot write the answer", st >= 400, (st, body))
st, body = call("POST", GUEST_URL, body=gbody(attachment_url="private-files/complaints/x.jpg"))
check("GUEST: a guest cannot attach a file", st >= 400, (st, body))
st, body = call("POST", GUEST_URL, body={"title": "Not marked", "description": "No guest flag given"})
check("GUEST: a report without the guest mark is refused", st >= 400, (st, body))
st, rows = call("GET", GUEST_URL)
check("GUEST: a guest cannot read any report", st >= 400 or rows == [], (st, rows))
st, body = call("POST", GUEST_URL, tok["newbie"], body=gbody(title="From a non-verified account"))
check("GUEST: a logged-in but NOT verified account reports as unregistered", st == 201, (st, body))
st, body = call("POST", GUEST_URL, tok["citizen"], body=gbody(title="Verified as guest"))
check("GUEST: a verified citizen cannot hide as unregistered", st in (401, 403), (st, body))
st, body = call("POST", GUEST_URL, body=gbody(title="Third guest report"))
check("GUEST: third report from this connection is accepted", st == 201, (st, body))
st, body = call("POST", GUEST_URL, body=gbody(title="Fourth guest report"))
check("GUEST: a fourth report from the same connection within 24 h is refused",
      st >= 400 and "Too many reports" in json.dumps(body), (st, body))

# ---- a verified citizen: photo in his own folder, daily limit ----
CU = ids["citizen"]
PTAG = str(int(time.time()))[-6:]
png = b"\x89PNG\r\n\x1a\n" + b"0" * 200
st, body = upload(tok["citizen"], "private-files", f"complaints/c/{CU}/{PTAG}.png", png, "image/png")
check("PHOTO: a citizen uploads a photo into his own folder", st in (200, 201), (st, body))
st, body = upload(tok["citizen"], "private-files", f"complaints/c/{ids['newbie']}/{PTAG}.png", png, "image/png")
check("PHOTO: ... not into another person's folder", st >= 400, (st, body))
st, body = upload(tok["citizen"], "private-files", f"complaints/c/{CU}/{PTAG}.pdf", b"%PDF-1.4", "application/pdf")
check("PHOTO: ... only images (no PDF)", st >= 400, (st, body))
st, body = upload(None, "private-files", f"complaints/c/{CU}/{PTAG}-g.png", png, "image/png")
check("PHOTO: a guest cannot upload", st >= 400, (st, body))
st, rows = call("POST", "/rest/v1/complaints", tok["citizen"], prefer=R, body={
    "citizen_id": ME, "title": "Pothole with photo", "description": "See the picture",
    "attachment_url": f"private-files/complaints/c/{CU}/{PTAG}.png"})
check("PHOTO: a report can point to his own photo", st == 201, (st, rows))
st, body = call("POST", "/rest/v1/complaints", tok["citizen"], body={
    "citizen_id": ME, "title": "Other photo", "description": "Someone else's file",
    "attachment_url": f"private-files/complaints/c/{ids['newbie']}/x.png"})
check("PHOTO: ... but not to someone else's file", st in (401, 403), (st, body))
sql(f"insert into public.complaints (citizen_id, title, description, created_at) "
    f"select '{ME}', 'Limit test ' || g, 'Filling the daily limit', now() from generate_series(1, 10) g")
st, body = call("POST", "/rest/v1/complaints", tok["citizen"], body={
    "citizen_id": ME, "title": "Eleventh report", "description": "Over the daily limit"})
check("LIMIT: a citizen can send at most 10 reports per 24 h",
      st >= 400 and "at most 10" in json.dumps(body), (st, body))
sql(f"delete from public.complaints where title like 'Limit test %' and citizen_id = '{ME}'")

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

# my_household() for the users app (25_my_household.sql)
sql(f"update public.households set notes = 'INTERNAL NOTE {TAG}', address = 'Street {TAG}' where id = '{H1}'")
st, rows = call("POST", "/rest/v1/rpc/my_household", tok["citizen"], body={})
check("HOUSEHOLD: the head sees his household (number, address)",
      st == 200 and any(r.get("household_number") == f"T{TAG}-H1" and r.get("address") == f"Street {TAG}" for r in rows),
      (st, rows))
check("HOUSEHOLD: ... only his own household, never another one",
      st == 200 and all(r.get("household_number") != f"T{TAG}-H2" for r in rows), rows)
check("HOUSEHOLD: ... and never the internal notes",
      st == 200 and all("notes" not in r for r in rows) and f"INTERNAL NOTE {TAG}" not in json.dumps(rows), rows)
st, rows = call("POST", "/rest/v1/rpc/my_household", tok["frozen_citizen"], body={})
check("HOUSEHOLD: a frozen account gets nothing", st == 200 and rows == [], (st, rows))
st, body = call("POST", "/rest/v1/rpc/my_household", body={})
check("HOUSEHOLD: guests cannot call my_household", st >= 400, (st, body))

# every member sees his household (25): a member who is NOT the head
code, _ = sql(f"select 1")
mem_id = create_user("70000019")
MEM = first(call("POST", "/rest/v1/citizens", A, prefer=R, body={
    "full_name": f"Member {TAG}", "profile_id": mem_id, "household_id": H1,
    "household_role": "child"})[1]).get("id")
mem_tok = login("70000019")
st, rows = call("POST", "/rest/v1/rpc/my_household", mem_tok, body={})
check("HOUSEHOLD: a member (not the head) sees his household",
      st == 200 and len(rows) == 1 and rows[0].get("household_number") == f"T{TAG}-H1"
      and rows[0].get("my_role") == "child" and rows[0].get("i_am_head") is False, (st, rows))
st, rows = call("POST", "/rest/v1/rpc/my_household", tok["citizen"], body={})
check("HOUSEHOLD: the head sees he is the head (role head)",
      st == 200 and rows and rows[0].get("i_am_head") is True and rows[0].get("my_role") == "head", (st, rows))
st, rows = call("POST", "/rest/v1/rpc/my_household_members", mem_tok, body={})
names = [r.get("full_name") for r in rows] if st == 200 else []
check("HOUSEHOLD: members see the names of their household's members (head first)",
      st == 200 and len(rows) == 2 and rows[0].get("is_head") is True and f"Member {TAG}" in names, (st, rows))
check("HOUSEHOLD: ... and nothing else about them (only name and relation)",
      st == 200 and all(set(r) == {"full_name", "household_role", "is_head", "is_me"} for r in rows), rows)
st, rows = call("POST", "/rest/v1/rpc/my_household_members", tok["newbie"], body={})
check("HOUSEHOLD: an account without a citizen record gets no members", st == 200 and rows == [], (st, rows))
st, body = call("POST", "/rest/v1/rpc/my_household_members", body={})
check("HOUSEHOLD: guests cannot list members", st >= 400, (st, body))
st, body = call("PATCH", f"/rest/v1/citizens?id=eq.{ME}", A, body={"household_id": H2})
check("HOUSEHOLD: the head cannot be moved out of his household",
      st >= 400 and "head of household" in json.dumps(body), (st, body))
st, body = call("PATCH", f"/rest/v1/households?id=eq.{H2}", A, body={"head_of_household": ME})
check("HOUSEHOLD: a person living in another household cannot become head here",
      st >= 400 and "lives in household" in json.dumps(body), (st, body))
st, body = call("PATCH", f"/rest/v1/households?id=eq.{H1}", A, body={"head_of_household": MEM})
code, out = sql(f"select household_role from public.citizens where id = '{MEM}' union all "
                f"select coalesce(household_role, '-') from public.citizens where id = '{ME}'")
check("HOUSEHOLD: changing the head: new head gets role head, old head keeps living there",
      st in (200, 204) and out.splitlines() == ["head", "-"], (st, body, out))
call("PATCH", f"/rest/v1/households?id=eq.{H1}", A, body={"head_of_household": ME})
sql(f"update public.citizens set archived_at = now(), archive_reason = 'test data', profile_id = null "
    f"where id = '{MEM}'")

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
    "citizen_id": hadi.get("id"), "title": "Test report", "description": "Some description"})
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

# ---------------------------------------------------------------- notifications (26)
NT = login(PHONES["citizen"])
NOTE_URL = "/rest/v1/notifications"
def my_notes(token, kind=None):
    q = NOTE_URL + "?order=id.desc" + (f"&kind=eq.{kind}" if kind else "")
    return call("GET", q, token)

before = len(my_notes(NT)[1] or [])
inv = first(call("POST", "/rest/v1/invoices", AD, prefer=R, body={
    "invoice_number": f"T{TAG}-N1", "citizen_id": ME, "currency": "USD",
    "description": "Notification test bill"})[1])
st, rows = my_notes(NT, "new_bill")
check("NOTIFY: a new bill notifies its citizen",
      st == 200 and any(r["data"].get("invoice_number") == f"T{TAG}-N1" for r in rows), (st, rows[:2]))
call("POST", "/rest/v1/invoice_items", AD, body={"invoice_id": inv.get("id"), "description": "x",
                                                "quantity": 1, "unit_price": 40})
call("POST", "/rest/v1/payments", AD, body={"invoice_id": inv.get("id"), "amount": 15, "currency": "USD"})
st, rows = my_notes(NT, "payment")
check("NOTIFY: a payment notifies its citizen (amount, receipt)",
      st == 200 and any(r["data"].get("invoice_number") == f"T{TAG}-N1" and float(r["data"].get("amount")) == 15
                        and str(r["data"].get("receipt_number", "")).startswith("RCP-") for r in rows), (st, rows[:2]))
call("POST", "/rest/v1/annual_fees", AD, body={"citizen_id": ME, "fee_name": f"Municipal fee {TAG}",
                                              "fiscal_year": 2031, "amount": 25, "currency": "USD"})
st, rows = my_notes(NT, "new_fee")
check("NOTIFY: a new fee notifies its citizen",
      st == 200 and any(r["data"].get("fee_name") == f"Municipal fee {TAG}" for r in rows), (st, rows[:2]))
rep = first(call("POST", "/rest/v1/complaints", NT, prefer=R, body={
    "citizen_id": ME, "title": f"Notify report {TAG}", "description": "Testing notifications"})[1])
call("PATCH", f"/rest/v1/complaints?id=eq.{rep.get('id')}", AD,
     body={"status": "resolved", "resolution": "Fixed today."})
st, rows = my_notes(NT, "report_status")
check("NOTIFY: a report status change notifies its citizen (with the answer)",
      st == 200 and any(r["data"].get("title") == f"Notify report {TAG}" and r["data"].get("status") == "resolved"
                        and r["data"].get("answer") == "Fixed today." for r in rows), (st, rows[:2]))
code, out = sql(f"select count(*) from public.notifications where profile_id = '{pend_id}' and kind = 'request_status'")
check("NOTIFY: account request decisions notify the person who signed up", code == 0 and int(out or 0) >= 3, out)

# cancellations (26)
pay = first(call("GET", f"/rest/v1/payments?invoice_id=eq.{inv.get('id')}&select=id", AD)[1])
call("PATCH", f"/rest/v1/payments?id=eq.{pay.get('id')}", AD,
     body={"cancelled_at": "now()", "cancel_reason": "Entered twice"})
st, rows = my_notes(NT, "payment_cancelled")
check("NOTIFY: a cancelled payment notifies its citizen (with the reason)",
      st == 200 and any(r["data"].get("invoice_number") == f"T{TAG}-N1" and r["data"].get("reason") == "Entered twice"
                        for r in rows), (st, rows[:2]))
inv2 = first(call("POST", "/rest/v1/invoices", AD, prefer=R, body={
    "invoice_number": f"T{TAG}-N2", "citizen_id": ME, "currency": "USD", "description": "Bill to cancel"})[1])
call("PATCH", f"/rest/v1/invoices?id=eq.{inv2.get('id')}", AD,
     body={"status": "cancelled", "cancel_reason": "Created by mistake"})
st, rows = my_notes(NT, "bill_cancelled")
check("NOTIFY: a cancelled bill notifies its citizen (with the reason)",
      st == 200 and any(r["data"].get("invoice_number") == f"T{TAG}-N2" and r["data"].get("reason") == "Created by mistake"
                        for r in rows), (st, rows[:2]))
fee = first(call("POST", "/rest/v1/annual_fees", AD, prefer=R, body={
    "citizen_id": ME, "fee_name": f"Municipal fee {TAG}-X", "fiscal_year": 2032, "amount": 30, "currency": "USD"})[1])
fbill = first(call("POST", "/rest/v1/invoices", AD, prefer=R, body={
    "invoice_number": f"T{TAG}-N3", "citizen_id": ME, "currency": "USD", "annual_fee_id": fee.get("id"),
    "description": "Bill of the fee"})[1])
call("PATCH", f"/rest/v1/annual_fees?id=eq.{fee.get('id')}", AD,
     body={"status": "exempted", "exempt_reason": "Family in need"})
st, rows = my_notes(NT, "fee_exempted")
check("NOTIFY: an exemption notifies its citizen (with the reason)",
      st == 200 and any(r["data"].get("fee_name") == f"Municipal fee {TAG}-X" and r["data"].get("reason") == "Family in need"
                        for r in rows), (st, rows[:2]))
st, rows = my_notes(NT, "bill_cancelled")
code, out = sql(f"select status from public.invoices where id = '{fbill.get('id')}'")
check("NOTIFY: ... only ONE message: the fee's bill is cancelled without a second notification",
      out == "cancelled" and not any(r["data"].get("invoice_number") == f"T{TAG}-N3" for r in rows), (out, rows[:3]))

st, rows = my_notes(tok["newbie"])
check("NOTIFY: another account sees none of these",
      st == 200 and not any(f"T{TAG}-N1" in json.dumps(r) or f"Notify report {TAG}" in json.dumps(r) for r in rows),
      (st, rows[:2]))
st, rows = call("GET", NOTE_URL)
check("NOTIFY: guests cannot read notifications", st >= 400 or rows == [], (st, rows))
st, body = call("POST", NOTE_URL, NT, body={"profile_id": ids["citizen"], "kind": "payment", "data": {}})
check("NOTIFY: nobody can write a notification from the app", st >= 400, (st, body))
first_id = my_notes(NT)[1][0]["id"]
st, body = call("PATCH", f"{NOTE_URL}?id=eq.{first_id}", NT, body={"kind": "new_fee"})
check("NOTIFY: a notification cannot be edited", st >= 400, (st, body))

st, unread = call("GET", NOTE_URL + "?read_at=is.null&select=id", NT)
st2, n = call("POST", "/rest/v1/rpc/mark_notifications_read", NT, body={"p_ids": [first_id]})
st3, unread2 = call("GET", NOTE_URL + "?read_at=is.null&select=id", NT)
check("NOTIFY: mark one as read", st2 == 200 and n == 1 and len(unread2) == len(unread) - 1, (st2, n))
st2, n = call("POST", "/rest/v1/rpc/mark_notifications_read", NT, body={})
st3, unread3 = call("GET", NOTE_URL + "?read_at=is.null&select=id", NT)
check("NOTIFY: mark all as read", st2 == 200 and unread3 == [], (st2, n, unread3))
code, out = sql(f"select count(*) from public.notifications where profile_id = '{ids['newbie']}' and read_at is not null")
st, n = call("POST", "/rest/v1/rpc/mark_notifications_read", tok["newbie"], body={"p_ids": [first_id]})
check("NOTIFY: nobody can mark someone else's notification", st == 200 and n == 0, (st, n))
st, body = call("POST", "/rest/v1/rpc/mark_notifications_read", body={})
check("NOTIFY: guests cannot mark notifications", st >= 400, (st, body))

# ---------------------------------------------------------------- contact info (27)
st, rows = call("GET", "/rest/v1/municipality_settings?select=id", AD)
SET_ID = first(rows).get("id") or first(call("POST", "/rest/v1/municipality_settings", AD, prefer=R,
                                             body={"municipality_name": "Test municipality"})[1]).get("id")
st, rows = call("PATCH", f"/rest/v1/municipality_settings?id=eq.{SET_ID}", AD, prefer=R, body={
    "whatsapp": "+961 7 123 456", "opening_hours": "Mon-Fri 8:00-14:00",
    "latitude": 33.89, "longitude": 35.50, "emergency_numbers": "Civil defense: 125\nRed Cross: 140"})
check("CONTACT: the admin fills in the contact details", st == 200 and first(rows).get("opening_hours") == "Mon-Fri 8:00-14:00", (st, rows))
st, rows = call("GET", "/rest/v1/municipality_settings?select=whatsapp,opening_hours,latitude,emergency_numbers")
check("CONTACT: everybody (guests too) can read them",
      st == 200 and first(rows).get("whatsapp") == "+961 7 123 456" and "Red Cross: 140" in first(rows).get("emergency_numbers", ""), (st, rows))
st, rows = call("PATCH", f"/rest/v1/municipality_settings?id=eq.{SET_ID}", tok["citizen"], prefer=R,
                body={"opening_hours": "hacked"})
check("CONTACT: a citizen cannot change them", st >= 400 or rows == [], (st, rows))
st, rows = call("PATCH", f"/rest/v1/municipality_settings?id=eq.{SET_ID}", prefer=R, body={"opening_hours": "hacked"})
check("CONTACT: a guest cannot change them", st >= 400 or rows == [], (st, rows))
st, body = call("PATCH", f"/rest/v1/municipality_settings?id=eq.{SET_ID}", AD, body={"latitude": 123})
check("CONTACT: an impossible map location is refused", st >= 400, (st, body))

# ---------------------------------------------------------------- poll voting (28)
PT = login(PHONES["citizen"])
POLL_URL = "/rest/v1/polls"
sql("delete from public.polls where title ~ '^Poll [0-9]{6}'")


def make_poll(name, options, **extra):
    p = first(call("POST", POLL_URL, AD, prefer=R, body={"title": f"Poll {TAG} {name}", **extra})[1])
    opts = [first(call("POST", "/rest/v1/poll_options", AD, prefer=R, body={
        "poll_id": p.get("id"), "option_text": o, "display_order": i})[1]).get("id")
        for i, o in enumerate(options)]
    return p.get("id"), opts


P1, O1 = make_poll("single", ["Yes", "No", "Maybe"])
P2, O2 = make_poll("multi", ["Park", "Library", "Road"], allow_multiple_votes=True)
P3, O3 = make_poll("closed", ["A", "B"], status="closed")
P4, O4 = make_poll("future", ["A", "B"], start_date="2099-01-01T00:00:00Z")
vote = lambda token, poll, opts: call("POST", "/rest/v1/rpc/cast_poll_vote", token,
                                      body={"p_poll": poll, "p_options": opts})
results_of = lambda token, poll: call("POST", "/rest/v1/rpc/poll_results", token, body={"p_poll": poll})

st, rows = call("GET", f"/rest/v1/poll_options?poll_id=eq.{P1}&select=id")
check("POLL: guests see open polls and their options", st == 200 and len(rows) == 3, (st, rows))
st, body = vote(None, P1, [O1[0]])
check("POLL: a guest cannot vote", st >= 400, (st, body))
st, body = vote(tok["newbie"], P1, [O1[0]])
check("POLL: a not-verified account cannot vote", st >= 400 and "verified" in str(body), (st, body))
st, body = call("POST", "/rest/v1/poll_votes", PT, body={
    "poll_id": P1, "option_id": O1[0], "profile_id": ids["citizen"]})
check("POLL: nobody votes around the function (direct insert refused)", st >= 400, (st, body))
st, rows = results_of(PT, P1)
check("POLL: no results before you vote", st == 200 and rows == [], (st, rows))
st, body = vote(PT, P1, [O1[0], O1[1]])
check("POLL: a one-choice poll refuses two options", st >= 400 and "only one" in str(body), (st, body))
st, body = vote(PT, P1, [O2[0]])
check("POLL: an option of another poll is refused", st >= 400, (st, body))
st, body = vote(PT, P1, [])
check("POLL: voting with no option is refused", st >= 400, (st, body))
st, body = vote(PT, P1, [O1[1]])
check("POLL: a verified citizen votes", st in (200, 204), (st, body))
st, body = vote(PT, P1, [O1[1]])
check("POLL: the same person cannot vote twice", st >= 400 and "already voted" in str(body), (st, body))
st, body = vote(PT, P1, [O1[2]])
check("POLL: ... not even for another option", st >= 400, (st, body))
PT2 = login(PHONES["citizen"])  # another device of the same person
st, body = vote(PT2, P1, [O1[0]])
check("POLL: ... not even from another device", st >= 400, (st, body))
st, rows = results_of(PT, P1)
counts = {r["option_id"]: r["votes"] for r in rows} if isinstance(rows, list) else {}
check("POLL: after voting the citizen sees the results",
      st == 200 and counts == {O1[0]: 0, O1[1]: 1, O1[2]: 0} and first(rows).get("voters") == 1, (st, rows))
st, rows = call("POST", "/rest/v1/rpc/my_poll_votes", PT, body={})
check("POLL: my_poll_votes shows what I voted",
      st == 200 and {"poll_id": P1, "option_id": O1[1]} in rows, (st, rows))
st, body = vote(PT, P2, [O2[0], O2[2], O2[0]])
code, n = sql(f"select count(*) from public.poll_votes where poll_id = '{P2}'")
check("POLL: a several-choices poll takes several options (each once)", st in (200, 204) and n == "2", (st, body, n))
st, body = vote(PT, P2, [O2[1]])
check("POLL: ... and then the vote is closed for this person", st >= 400, (st, body))
st, body = vote(PT, P3, [O3[0]])
check("POLL: a closed poll refuses votes", st >= 400, (st, body))
st, body = vote(PT, P4, [O4[0]])
check("POLL: a poll that has not started refuses votes", st >= 400, (st, body))
st, rows = call("GET", f"/rest/v1/poll_votes?poll_id=eq.{P1}", PT)
check("POLL: citizens cannot read the votes table (who voted what)", st >= 400 or rows == [], (st, rows))
st, rows = call("DELETE", f"/rest/v1/poll_votes?poll_id=eq.{P1}", PT, prefer=R)
code, n = sql(f"select count(*) from public.poll_votes where poll_id = '{P1}'")
check("POLL: a vote cannot be taken back", n == "1", (st, rows, n))
st, rows = results_of(tok["newbie"], P1)
check("POLL: a not-verified account sees no results", st >= 400 or rows == [], (st, rows))
st, rows = results_of(None, P1)
check("POLL: guests see no results", st >= 400, (st, rows))
st, rows = call("GET", f"/rest/v1/poll_votes?poll_id=eq.{P1}&select=citizen_id", AD)
check("POLL: the admin sees the votes, tied to the citizen record",
      st == 200 and len(rows) == 1 and rows[0]["citizen_id"], (st, rows))
sql("delete from public.polls where title ~ '^Poll [0-9]{6}'")

# ---------------------------------------------------------------- appointments (29)
import datetime as _dt
AT = login(PHONES["citizen"])
CIT_ID = first(call("POST", "/rest/v1/rpc/my_citizen_record", AT, body={})[1]).get("id")
sql(f"delete from public.pen_appointments where citizen_id = '{CIT_ID}'")
sql("delete from public.notifications where kind = 'appointment'")  # from the FLOW tests above
day = lambda n: (_dt.date.today() + _dt.timedelta(days=n)).isoformat()
ask = lambda token, **kw: call("POST", "/rest/v1/rpc/request_appointment", token, body={
    "p_subject": kw.get("subject", f"WF {TAG} meeting"), "p_description": kw.get("details", "About my permit"),
    "p_date": kw.get("date", day(3)), "p_time": kw.get("time", "10:00")})
mine = lambda token=AT: call("POST", "/rest/v1/rpc/my_appointments", token, body={})
appt_notes = lambda: call("GET", "/rest/v1/notifications?kind=eq.appointment&order=id.desc", AT)[1]

st, body = ask(None)
check("APPT: a guest cannot ask for an appointment", st >= 400, (st, body))
st, body = ask(tok["newbie"])
check("APPT: a not-verified account cannot ask", st >= 400 and "verified" in str(body), (st, body))
st, body = call("POST", "/rest/v1/pen_appointments", AT, body={
    "citizen_id": CIT_ID, "appointment_date": day(3), "appointment_time": "10:00", "subject": "direct"})
check("APPT: nobody writes the table directly", st >= 400, (st, body))
st, body = ask(AT, date=day(0))
check("APPT: today is refused (from tomorrow)", st >= 400 and "tomorrow" in str(body), (st, body))
st, body = ask(AT, date=day(61))
check("APPT: more than 60 days ahead is refused", st >= 400, (st, body))
st, body = ask(AT, time="19:30")
check("APPT: a time outside 07:00-18:00 is refused", st >= 400 and "07:00" in str(body), (st, body))
st, body = ask(AT, subject="ab")
check("APPT: a too short subject is refused", st >= 400, (st, body))
st, body = ask(AT, details="x" * 1001)
check("APPT: too long details are refused", st >= 400, (st, body))

st, A1 = ask(AT)
check("APPT: a verified citizen asks for an appointment", st == 200 and isinstance(A1, str), (st, A1))
row = first(call("GET", f"/rest/v1/pen_appointments?id=eq.{A1}", AD)[1])
check("APPT: it arrives as pending, 'requested in the app', for his record",
      row.get("status") == "pending" and row.get("requested_in_app") is True and row.get("citizen_id") == CIT_ID, row)
check("APPT: no notification for his own request", appt_notes() == [], appt_notes())
st, rows = mine()
check("APPT: he sees it in my_appointments", st == 200 and any(r["id"] == A1 for r in rows), (st, rows))
check("APPT: my_appointments has no internal notes", "notes" not in first(rows), first(rows).keys())
st, rows = call("GET", f"/rest/v1/pen_appointments?id=eq.{A1}", AT)
check("APPT: citizens cannot read the table (internal notes)", st >= 400 or rows == [], (st, rows))
st, rows = mine(tok["newbie"])
check("APPT: a not-verified account sees no appointments", st == 200 and rows == [], (st, rows))

# the admin confirms and moves it
call("PATCH", f"/rest/v1/pen_appointments?id=eq.{A1}", AD, body={"notes": "internal: bring the file"})
st, _ = call("PATCH", f"/rest/v1/pen_appointments?id=eq.{A1}", AD, body={"status": "confirmed"})
n = appt_notes()
check("APPT: confirmed -> the citizen is notified",
      st in (200, 204) and len(n) == 1 and n[0]["data"]["status"] == "confirmed" and n[0]["data"]["time"] == "10:00", (st, n))
call("PATCH", f"/rest/v1/pen_appointments?id=eq.{A1}", AD, body={"appointment_time": "11:30"})
n = appt_notes()
check("APPT: moved to another time -> notified (moved)",
      len(n) == 2 and n[0]["data"]["moved"] is True and n[0]["data"]["time"] == "11:30", n)
call("PATCH", f"/rest/v1/pen_appointments?id=eq.{A1}", AD, body={"notes": "internal again"})
check("APPT: an internal note change does not notify", len(appt_notes()) == 2)

# limits: 3 upcoming
A2 = ask(AT, date=day(4))[1]; A3 = ask(AT, date=day(5))[1]
st, body = ask(AT, date=day(6))
check("APPT: at most 3 upcoming appointments", st >= 400 and "3 upcoming" in str(body), (st, body))

# he cancels one
st, body = call("POST", "/rest/v1/rpc/cancel_my_appointment", AT, body={"p_id": A2, "p_reason": "I am travelling"})
row = first(call("GET", f"/rest/v1/pen_appointments?id=eq.{A2}", AD)[1])
check("APPT: he cancels his own appointment (reason kept for the admin)",
      st in (200, 204) and row.get("status") == "cancelled" and row.get("cancelled_by_citizen") is True
      and row.get("status_note") == "I am travelling", (st, body, row))
check("APPT: no notification for his own cancellation", len(appt_notes()) == 2)
st, body = call("POST", "/rest/v1/rpc/cancel_my_appointment", AT, body={"p_id": A2})
check("APPT: a cancelled appointment cannot be cancelled again", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/cancel_my_appointment", tok["newbie"], body={"p_id": A3})
check("APPT: nobody else can cancel it", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/cancel_my_appointment", AT, body={"p_id": A3})
row = first(call("GET", f"/rest/v1/pen_appointments?id=eq.{A3}", AD)[1])
check("APPT: cancelling without a reason works", st in (200, 204) and row.get("status") == "cancelled", (st, body))
st, A4 = ask(AT, date=day(6))
check("APPT: after cancelling he can ask again", st == 200, (st, A4))

# the admin cancels -> notified with the reason; reopening clears 'by the citizen'
st, _ = call("PATCH", f"/rest/v1/pen_appointments?id=eq.{A4}", AD,
             body={"status": "cancelled", "status_note": "The mayor is away that day"})
n = appt_notes()
check("APPT: cancelled by the admin -> notified with the reason",
      n and n[0]["data"]["status"] == "cancelled" and n[0]["data"]["note"] == "The mayor is away that day", n[:1])
call("PATCH", f"/rest/v1/pen_appointments?id=eq.{A2}", AD, body={"status": "pending"})
row = first(call("GET", f"/rest/v1/pen_appointments?id=eq.{A2}", AD)[1])
check("APPT: reopened by the admin -> no longer 'cancelled by the citizen'", row.get("cancelled_by_citizen") is False, row)

# the admin books one for him -> notified
st, rows = call("POST", "/rest/v1/pen_appointments", AD, prefer=R, body={
    "citizen_id": CIT_ID, "appointment_date": day(10), "appointment_time": "09:00",
    "subject": f"WF {TAG} booked by the office", "status": "confirmed"})
n = appt_notes()
check("APPT: booked by the admin -> notified", st == 201 and n[0]["data"]["subject"].endswith("booked by the office"), (st, n[:1]))

# 5 requests a day
sql(f"update public.pen_appointments set status = 'cancelled', status_note = 'x' where citizen_id = '{CIT_ID}'")
for i in range(5 - int(sql(f"select count(*) from public.pen_appointments where citizen_id = '{CIT_ID}' and requested_in_app and created_at > now() - interval '24 hours'")[1])):
    ask(AT, date=day(7 + i)); sql(f"update public.pen_appointments set status = 'cancelled', status_note = 'x' where citizen_id = '{CIT_ID}'")
st, body = ask(AT, date=day(20))
check("APPT: at most 5 requests a day", st >= 400 and "Too many" in str(body), (st, body))
sql(f"delete from public.pen_appointments where citizen_id = '{CIT_ID}'")
sql("delete from public.notifications where kind = 'appointment'")

# ---------------------------------------------------------------- payment proofs (30)
import datetime as _dt2
PP = login(PHONES["citizen"])
PUID = ids["citizen"]
pbill = first(call("POST", "/rest/v1/invoices", AD, prefer=R, body={
    "invoice_number": f"T{TAG}-PP1", "citizen_id": ME, "currency": "USD", "description": "Proof test bill"})[1])
PB = pbill.get("id")
call("POST", "/rest/v1/invoice_items", AD, body={"invoice_id": PB, "description": "x", "quantity": 1, "unit_price": 100})
other_bill = first(call("POST", "/rest/v1/invoices", AD, prefer=R, body={
    "invoice_number": f"T{TAG}-PP2", "currency": "USD", "description": "Somebody else's bill"})[1]).get("id")
pday = lambda n: (_dt2.date.today() - _dt2.timedelta(days=n)).isoformat()
PHOTO = f"private-files/payment-proofs/{PUID}/{PTAG}.png"
st_up, body_up = upload(PP, "private-files", f"payment-proofs/{PUID}/{PTAG}.png", png, "image/png")
check("PROOF: a verified citizen uploads the receipt photo in his folder", st_up in (200, 201), (st_up, body_up))
st, body = upload(PP, "private-files", f"payment-proofs/{ids['newbie']}/{PTAG}.png", png, "image/png")
check("PROOF: ... not in somebody else's folder", st >= 400, (st, body))
st, body = upload(tok["newbie"], "private-files", f"payment-proofs/{ids['newbie']}/{PTAG}.png", png, "image/png")
check("PROOF: a not-verified account cannot upload a proof photo", st >= 400, (st, body))
send = lambda token, **kw: call("POST", "/rest/v1/rpc/submit_payment_proof", token, body={
    "p_invoice": kw.get("bill", PB), "p_amount": kw.get("amount", 60), "p_method": kw.get("method", "omt"),
    "p_reference": kw.get("ref", "OMT-123456"), "p_paid_on": kw.get("day", pday(1)),
    "p_photo": kw.get("photo", PHOTO), "p_note": kw.get("note")})

st, body = send(None)
check("PROOF: a guest cannot send a proof", st >= 400, (st, body))
st, body = send(tok["newbie"])
check("PROOF: a not-verified account cannot send a proof", st >= 400 and "verified" in str(body), (st, body))
st, body = send(PP, bill=other_bill)
check("PROOF: not for somebody else's bill", st >= 400 and "not found" in str(body), (st, body))
st, body = send(PP, amount=150)
check("PROOF: not more than what is left", st >= 400 and "left to pay" in str(body), (st, body))
st, body = send(PP, amount=0)
check("PROOF: the amount must be more than 0", st >= 400, (st, body))
st, body = send(PP, method="bitcoin")
check("PROOF: an unknown method is refused", st >= 400, (st, body))
st, body = send(PP, day=pday(-1))
check("PROOF: a payment day in the future is refused", st >= 400 and "60 days" in str(body), (st, body))
st, body = send(PP, day=pday(61))
check("PROOF: a payment day older than 60 days is refused", st >= 400, (st, body))
st, body = send(PP, photo=f"private-files/payment-proofs/{ids['newbie']}/x.png")
check("PROOF: a photo outside his folder is refused", st >= 400 and "photo" in str(body), (st, body))
st, body = call("POST", "/rest/v1/payment_proofs", PP, body={
    "invoice_id": PB, "amount": 60, "currency": "USD", "method": "omt", "paid_on": pday(1), "photo_url": PHOTO})
check("PROOF: nobody writes the table directly", st >= 400, (st, body))

st, P1 = send(PP, note="Sent from Sweissa OMT office")
check("PROOF: a verified citizen sends a proof for his bill", st == 200 and isinstance(P1, str), (st, P1))
row = first(call("GET", f"/rest/v1/payment_proofs?id=eq.{P1}", AD)[1])
check("PROOF: it waits for the admin, in the bill's currency, for his record",
      row.get("status") == "pending" and row.get("currency") == "USD" and row.get("citizen_id") == ME, row)
st, body = send(PP, amount=10)
check("PROOF: only one proof waiting per bill", st >= 400 and "already waiting" in str(body), (st, body))
st, rows = call("GET", f"/rest/v1/payment_proofs?invoice_id=eq.{PB}", PP)
check("PROOF: he reads his own proofs", st == 200 and len(rows) == 1, (st, rows))
st, rows = call("GET", f"/rest/v1/payment_proofs?invoice_id=eq.{PB}", tok["newbie"])
check("PROOF: nobody else reads them", st == 200 and rows == [], (st, rows))
st, body = call("PATCH", f"/rest/v1/payment_proofs?id=eq.{P1}", PP, body={"status": "approved"})
code, s_now = sql(f"select status from public.payment_proofs where id = '{P1}'")
check("PROOF: he cannot approve his own proof", s_now == "pending", (st, body, s_now))
st, body = call("POST", "/rest/v1/rpc/approve_payment_proof", PP, body={"p_id": P1})
check("PROOF: ... not even through the function", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/reject_payment_proof", AD, body={"p_id": P1, "p_reason": " "})
check("PROOF: rejecting needs a reason", st >= 400 and "reason" in str(body), (st, body))

# the admin rejects -> notified
st, body = call("POST", "/rest/v1/rpc/reject_payment_proof", AD, body={"p_id": P1, "p_reason": "The photo is not readable"})
notes = call("GET", "/rest/v1/notifications?kind=eq.proof_rejected&order=id.desc", PP)[1]
check("PROOF: rejected -> the citizen is notified with the reason",
      st in (200, 204) and notes and notes[0]["data"]["reason"] == "The photo is not readable"
      and notes[0]["data"]["invoice_number"] == f"T{TAG}-PP1", (st, body, notes[:1]))
st, body = call("POST", "/rest/v1/rpc/approve_payment_proof", AD, body={"p_id": P1})
check("PROOF: a decided proof cannot be decided again", st >= 400 and "already decided" in str(body), (st, body))

# he sends again; the admin approves (what really arrived: 50)
st, P2 = send(PP, amount=60, method="whish", ref="WH-777")
before_notes = len(call("GET", "/rest/v1/notifications?kind=eq.payment", PP)[1])
st, pay_id = call("POST", "/rest/v1/rpc/approve_payment_proof", AD, body={"p_id": P2, "p_amount": 50, "p_note": "50 arrived"})
pay = first(call("GET", f"/rest/v1/payments?id=eq.{pay_id}", AD)[1])
bill = first(call("GET", f"/rest/v1/invoices?id=eq.{PB}", AD)[1])
check("PROOF: approved -> a real payment with a receipt number (method whish, reference kept)",
      st == 200 and str(pay.get("receipt_number", "")).startswith("RCP-") and float(pay.get("amount", 0)) == 50
      and pay.get("payment_method") == "whish" and pay.get("reference_number") == "WH-777", (st, pay_id, pay))
check("PROOF: ... the bill is updated (partially paid, 50 left)",
      bill.get("status") == "partially_paid" and float(bill.get("paid_amount")) == 50, bill)
row = first(call("GET", f"/rest/v1/payment_proofs?id=eq.{P2}", AD)[1])
check("PROOF: ... the proof is approved and linked to the payment",
      row.get("status") == "approved" and row.get("payment_id") == pay_id and row.get("admin_note") == "50 arrived", row)
check("PROOF: ... the citizen gets the payment notification",
      len(call("GET", "/rest/v1/notifications?kind=eq.payment", PP)[1]) == before_notes + 1)
st, body = send(PP, amount=60)
check("PROOF: after the payment, only what is left (50) can be sent", st >= 400 and "left to pay" in str(body), (st, body))

# the admin cannot approve more than what is left (paid at the office meanwhile)
st, P3 = send(PP, amount=50)
call("POST", "/rest/v1/payments", AD, body={"invoice_id": PB, "amount": 30, "currency": "USD"})
st, body = call("POST", "/rest/v1/rpc/approve_payment_proof", AD, body={"p_id": P3})
code, s3 = sql(f"select status from public.payment_proofs where id = '{P3}'")
check("PROOF: approving more than what is left is refused (the proof stays waiting)",
      st >= 400 and "left to pay" in str(body) and s3 == "pending", (st, body, s3))
call("POST", "/rest/v1/rpc/reject_payment_proof", AD, body={"p_id": P3, "p_reason": "Paid at the office"})
call("POST", "/rest/v1/payments", AD, body={"invoice_id": PB, "amount": 20, "currency": "USD"})
st, body = send(PP, amount=1)
check("PROOF: a paid bill takes no proof", st >= 400 and "not waiting" in str(body), (st, body))
st, body = call("POST", "/rest/v1/rpc/approve_payment_proof", tok["newbie"], body={"p_id": P3})
check("PROOF: only the admin decides", st >= 400, (st, body))
st, rows = call("GET", "/rest/v1/payment_proofs?select=id", None)
check("PROOF: guests read nothing", st >= 400 or rows == [], (st, rows))
sql(f"delete from public.payment_proofs where invoice_id in (select id from public.invoices where invoice_number like 'T{TAG}-PP%')")

# ---------------------------------------------------------------- bill reminders (31)
code, TODAY = sql("select (now() at time zone 'Asia/Beirut')::date")
_d0 = _dt2.date.fromisoformat(TODAY)
rday = lambda n: (_d0 + _dt2.timedelta(days=n)).isoformat()
def rbill(no, due, price=50):
    b = first(call("POST", "/rest/v1/invoices", AD, prefer=R, body={
        "invoice_number": f"T{TAG}-RM{no}", "citizen_id": ME, "currency": "USD",
        "description": f"Reminder test {no}", "due_date": due})[1]).get("id")
    call("POST", "/rest/v1/invoice_items", AD, body={"invoice_id": b, "description": "x", "quantity": 1, "unit_price": price})
    return b
R1 = rbill(1, rday(2))      # due in 2 days  -> due soon
R2 = rbill(2, rday(-1))     # due yesterday  -> overdue
R3 = rbill(3, rday(10))     # far away       -> nothing
R4 = rbill(4, rday(-20))    # very old       -> nothing (no flood)
R5 = rbill(5, rday(1))      # paid           -> nothing
call("POST", "/rest/v1/payments", AD, body={"invoice_id": R5, "amount": 50, "currency": "USD"})
R6 = rbill(6, rday(1))      # cancelled      -> nothing
sql(f"update public.invoices set status = 'cancelled', cancel_reason = 'test' where id = '{R6}'")
R7 = rbill(7, rday(0))      # due today, partly paid -> due soon with what is left
call("POST", "/rest/v1/payments", AD, body={"invoice_id": R7, "amount": 20, "currency": "USD"})
OTHER_R = first(call("POST", "/rest/v1/invoices", AD, prefer=R, body={
    "invoice_number": f"T{TAG}-RM8", "currency": "USD", "description": "No citizen", "due_date": rday(1)})[1]).get("id")

def my_reminders():
    rows = call("GET", "/rest/v1/notifications?kind=in.(bill_due_soon,bill_overdue)&order=id.desc", PP)[1]
    return {(r["data"]["invoice_number"], r["kind"]): r for r in rows if str(r["data"].get("invoice_number", "")).startswith(f"T{TAG}-RM")}

st, body = call("POST", "/rest/v1/rpc/send_bill_reminders", PP)
check("REMIND: a citizen cannot run the reminder job", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/send_bill_reminders", AD)
check("REMIND: ... nor the admin through the API (only the daily job)", st >= 400, (st, body))
code, n1 = sql("select public.send_bill_reminders()")
got = my_reminders()
check("REMIND: the job runs and sends reminders", code == 0 and int(n1 or 0) >= 3, (code, n1))
r1 = got.get((f"T{TAG}-RM1", "bill_due_soon"))
check("REMIND: due in 2 days -> 'due soon' with days, amount and due date",
      r1 and r1["data"]["days"] == 2 and float(r1["data"]["amount"]) == 50 and r1["data"]["due_date"] == rday(2)
      and r1["data"]["currency"] == "USD", r1)
r2 = got.get((f"T{TAG}-RM2", "bill_overdue"))
check("REMIND: due yesterday -> 'overdue'", r2 and r2["data"]["days"] == -1, r2)
r7 = got.get((f"T{TAG}-RM7", "bill_due_soon"))
check("REMIND: due today, partly paid -> what is left (30)", r7 and float(r7["data"]["amount"]) == 30 and r7["data"]["days"] == 0, r7)
check("REMIND: nothing for a far bill, a very old bill, a paid bill, a cancelled bill",
      not any(k[0] in (f"T{TAG}-RM3", f"T{TAG}-RM4", f"T{TAG}-RM5", f"T{TAG}-RM6") for k in got), list(got))
check("REMIND: exactly 3 reminders for him", len(got) == 3, list(got))
code, cnt = sql(f"select count(*) from public.bill_reminders where invoice_id = '{OTHER_R}'")
check("REMIND: a bill without a citizen gets nothing", cnt == "0", cnt)

code, n2 = sql("select public.send_bill_reminders()")
check("REMIND: running again sends nothing new", len(my_reminders()) == 3, (n2, list(my_reminders())))

call("PATCH", f"/rest/v1/invoices?id=eq.{R1}", AD, body={"due_date": rday(1)})
sql("select public.send_bill_reminders()")
again = call("GET", "/rest/v1/notifications?kind=eq.bill_due_soon&order=id.desc&limit=1", PP)[1]
check("REMIND: the admin moves the due date -> a new reminder with the new date",
      again and again[0]["data"]["invoice_number"] == f"T{TAG}-RM1" and again[0]["data"]["due_date"] == rday(1), again[:1])

st, rows = call("GET", "/rest/v1/bill_reminders?select=invoice_id", PP)
check("REMIND: the citizen does not read the reminder log", st == 200 and rows == [], (st, rows))
st, rows = call("GET", f"/rest/v1/bill_reminders?invoice_id=eq.{R2}", AD)
check("REMIND: the admin reads it", st == 200 and len(rows) == 1 and rows[0]["kind"] == "bill_overdue", (st, rows))
st, body = call("POST", "/rest/v1/bill_reminders", AD, body={"invoice_id": R3, "kind": "bill_overdue", "due_date": rday(10)})
check("REMIND: nobody writes the log through the API", st >= 400, (st, body))
code, job = sql("select schedule || ' ' || command from cron.job where jobname = 'bill-reminders'")
check("REMIND: the daily job is scheduled (06:00 UTC)", job == "0 6 * * * select public.send_bill_reminders()", job)

# ---------------------------------------------------------------- fee reminders (31)
HR = H1  # the household he heads (HOUSEHOLD section)
check("FEEREM: he still heads household H1", sql(f"select head_of_household from public.households where id = '{HR}'")[1] == ME)
def rfee(name, due, citizen=True, amount=30, month=None):
    body = {"fee_name": f"RM{TAG} {name}", "fiscal_year": _d0.year, "amount": amount, "currency": "USD", "due_date": due}
    if citizen: body["citizen_id"] = ME
    else: body["household_id"] = HR
    if month: body["fee_month"] = month
    return first(call("POST", "/rest/v1/annual_fees", AD, prefer=R, body=body)[1]).get("id")
FA = rfee("yearly soon", rday(3))                       # his yearly fee, due in 3 days
FB = rfee("monthly late", rday(-2), month=_d0.month)    # his monthly fee, 2 days late
FC = rfee("household soon", rday(1), citizen=False)     # household fee -> the head (him)
FD = rfee("exempted", rday(1))
call("PATCH", f"/rest/v1/annual_fees?id=eq.{FD}", AD, body={"status": "exempted", "exempt_reason": "test"})
FE = rfee("billed", rday(1))                            # has an open bill -> only the bill reminds
first(call("POST", "/rest/v1/invoices", AD, prefer=R, body={
    "invoice_number": f"T{TAG}-RMF", "citizen_id": ME, "currency": "USD", "annual_fee_id": FE, "description": "fee bill"})[1])
FF = rfee("far", rday(20))
FG = rfee("no date", None)
sql("select public.send_bill_reminders()")
def my_fee_reminders():
    rows = call("GET", "/rest/v1/notifications?kind=in.(fee_due_soon,fee_overdue)&order=id.desc", PP)[1]
    return {(r["data"]["fee_name"], r["kind"]): r for r in rows if str(r["data"].get("fee_name", "")).startswith(f"RM{TAG} ")}
got = my_fee_reminders()
a = got.get((f"RM{TAG} yearly soon", "fee_due_soon"))
check("FEEREM: yearly fee due in 3 days -> 'fee due soon' (days, amount, year)",
      a and a["data"]["days"] == 3 and float(a["data"]["amount"]) == 30 and a["data"]["year"] == _d0.year
      and a["data"]["month"] is None and a["data"]["household"] is False, a)
b_ = got.get((f"RM{TAG} monthly late", "fee_overdue"))
check("FEEREM: monthly fee 2 days late -> 'fee overdue' with the month", b_ and b_["data"]["month"] == _d0.month and b_["data"]["days"] == -2, b_)
c_ = got.get((f"RM{TAG} household soon", "fee_due_soon"))
check("FEEREM: a household fee reminds the head of the household", c_ and c_["data"]["household"] is True, c_)
check("FEEREM: nothing for exempted, billed, far or undated fees", len(got) == 3, list(got))
sql("select public.send_bill_reminders()")
check("FEEREM: running again sends nothing new", len(my_fee_reminders()) == 3, list(my_fee_reminders()))
st, rows = call("GET", "/rest/v1/fee_reminders?select=fee_id", PP)
check("FEEREM: the citizen does not read the log", st == 200 and rows == [], (st, rows))
st, rows = call("GET", f"/rest/v1/fee_reminders?fee_id=eq.{FA}", AD)
check("FEEREM: the admin reads it", st == 200 and len(rows) == 1, (st, rows))

# ---------------------------------------------------------------- announcements (32)
send_ann = lambda token, **kw: call("POST", "/rest/v1/rpc/send_announcement", token, body={
    "p_title": kw.get("title", f"Water cut {TAG}"), "p_body": kw.get("body", "No water on Monday from 8:00 to 14:00."),
    "p_neighborhood": kw.get("area")})
st, body = send_ann(None)
check("ANN: a guest cannot send", st >= 400, (st, body))
st, body = send_ann(PP)
check("ANN: a citizen cannot send", st >= 400 and "administrator" in str(body), (st, body))
st, body = send_ann(AD, title="Hi")
check("ANN: the title needs 3 characters", st >= 400 and "title" in str(body), (st, body))
st, body = send_ann(AD, body="x" * 1001)
check("ANN: the text is at most 1000 characters", st >= 400 and "1000" in str(body), (st, body))
st, body = send_ann(AD, area=f"Nowhere{TAG}")
check("ANN: an empty neighbourhood is refused", st >= 400 and "neighbourhood" in str(body), (st, body))
st, body = call("POST", "/rest/v1/announcements", AD, body={"title": "x", "body": "y"})
check("ANN: nobody writes the table directly", st >= 400, (st, body))

code, expected = sql("select count(*) from public.profiles where role = 'user' and is_active")
st, n = send_ann(AD)
check("ANN: sent to everybody -> every active users-app account", st == 200 and str(n) == expected, (st, n, expected))
code, got_admin = sql(f"select count(*) from public.notifications n join public.profiles p on p.id = n.profile_id where n.kind = 'announcement' and p.role <> 'user' and n.data->>'title' = 'Water cut {TAG}'")
check("ANN: ... never the administrator or staff", got_admin == "0", got_admin)
mine = call("GET", "/rest/v1/notifications?kind=eq.announcement&order=id.desc&limit=1", PP)[1]
check("ANN: the citizen gets title and text", mine and mine[0]["data"]["title"] == f"Water cut {TAG}"
      and mine[0]["data"]["body"].startswith("No water on Monday") and mine[0]["data"]["neighborhood"] is None, mine[:1])
new_ = call("GET", "/rest/v1/notifications?kind=eq.announcement&order=id.desc&limit=1", tok["newbie"])[1]
check("ANN: a not-verified account gets it too", new_ and new_[0]["data"]["title"] == f"Water cut {TAG}", new_[:1])
row = first(call("GET", f"/rest/v1/announcements?title=eq.Water%20cut%20{TAG}", AD)[1])
check("ANN: kept with the number of accounts that got it", row.get("recipients") == int(expected) and row.get("sent_by") == ids["admin"], row)

sql(f"update public.citizens set neighborhood = 'Zone{TAG}' where id = '{ME}'")
st, n = send_ann(AD, title=f"Road closed {TAG}", area=f"Zone{TAG}")
check("ANN: one neighbourhood -> only its citizens (1)", st == 200 and n == 1, (st, n))
mine = call("GET", "/rest/v1/notifications?kind=eq.announcement&order=id.desc&limit=1", PP)[1]
check("ANN: ... he gets it, with the neighbourhood", mine and mine[0]["data"]["title"] == f"Road closed {TAG}"
      and mine[0]["data"]["neighborhood"] == f"Zone{TAG}", mine[:1])
new_ = call("GET", "/rest/v1/notifications?kind=eq.announcement&order=id.desc&limit=1", tok["newbie"])[1]
check("ANN: ... the others do not", new_ and new_[0]["data"]["title"] != f"Road closed {TAG}", new_[:1])
st, rows = call("GET", "/rest/v1/announcements?select=id", PP)
check("ANN: citizens do not read the announcement list", st == 200 and rows == [], (st, rows))
st, body = call("DELETE", f"/rest/v1/announcements?id=eq.{row.get('id')}", AD)
code, still = sql(f"select count(*) from public.announcements where id = '{row.get('id')}'")
check("ANN: a sent announcement cannot be deleted", still == "1", (st, body, still))

# ---------------------------------------------------------------- push notifications (33)
import json as _json, threading as _th, http.server as _hs
PUSHED = []
WA = []
class _FakeFcm(_hs.BaseHTTPRequestHandler):
    def do_POST(self):
        body = _json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        if self.path.startswith("/waapi"):          # fake WaAPI (35, signup)
            WA.append({"auth": self.headers.get("Authorization"), **body})
            off = str(body.get("chatId", "")).startswith("96171009099")
            self.send_response(422 if off else 200); self.send_header("Content-Type", "application/json"); self.end_headers()
            self.wfile.write(b'{"status":"error","message":"recipient is not a registered whatsapp user"}' if off
                             else b'{"status":"success","data":{"status":"success"}}')
            return
        PUSHED.append({"auth": self.headers.get("Authorization"), **body.get("message", {})})
        dead = str(body.get("message", {}).get("token", "")).startswith("dead")
        self.send_response(404 if dead else 200); self.send_header("Content-Type", "application/json"); self.end_headers()
        self.wfile.write(b'{"error":{"status":"NOT_FOUND","details":[{"errorCode":"UNREGISTERED"}]}}' if dead else b'{"name":"ok"}')
    def log_message(self, *a): pass
_srv = _hs.ThreadingHTTPServer(("0.0.0.0", 9099), _FakeFcm)
_th.Thread(target=_srv.serve_forever, daemon=True).start()
def pushed_until(pred, limit=20):
    t0 = time.time()
    while time.time() - t0 < limit:
        hits = [m for m in PUSHED if pred(m)]
        if hits: return hits
        time.sleep(0.3)
    return []
reg = lambda token, t, platform="web", lang="ar": call("POST", "/rest/v1/rpc/register_push_device", token,
    body={"p_token": t, "p_platform": platform, "p_lang": lang})
TOK_AR = f"tok-ar-{TAG}-" + "x" * 30
TOK_EN = f"tok-en-{TAG}-" + "y" * 30
st, body = reg(None, TOK_AR)
check("PUSH: a guest cannot register a device", st >= 400, (st, body))
st, body = reg(AD, TOK_AR)
check("PUSH: the administrator does not get citizen push", st >= 400, (st, body))
st, body = reg(PP, "short")
check("PUSH: a bad token is refused", st >= 400, (st, body))
st, body = reg(PP, TOK_AR, platform="fridge")
check("PUSH: an unknown platform is refused", st >= 400, (st, body))
st, body = reg(PP, TOK_AR)
st2, body2 = reg(PP, TOK_EN, platform="android", lang="en")
check("PUSH: a citizen registers his devices (web ar, android en)", st in (200, 204) and st2 in (200, 204), (st, body, st2, body2))
st, rows = call("GET", "/rest/v1/push_devices?select=token,lang,platform", PP)
mine = {r["token"]: r for r in rows} if st == 200 else {}
check("PUSH: he reads his devices with their language",
      mine.get(TOK_AR, {}).get("lang") == "ar" and mine.get(TOK_EN, {}).get("lang") == "en"
      and mine.get(TOK_EN, {}).get("platform") == "android", rows)
st, rows = call("GET", "/rest/v1/push_devices?select=token", tok["newbie"])
check("PUSH: nobody else reads them", st == 200 and rows == [], (st, rows))
st, body = call("POST", "/rest/v1/push_devices", PP, body={"token": "z" * 40, "profile_id": ids["citizen"]})
check("PUSH: nobody writes the table directly", st >= 400, (st, body))
for i in range(11):
    reg(PP, f"many-{TAG}-{i:02d}-" + "m" * 30)
code, n_dev = sql(f"select count(*) from public.push_devices where profile_id = '{ids['citizen']}'")
check("PUSH: at most 10 devices per account", n_dev == "10", n_dev)
code, kept = sql(f"select count(*) from public.push_devices where token in ('{TOK_AR}', '{TOK_EN}')")
sql(f"delete from public.push_devices where token like 'many-{TAG}-%'")
reg(PP, TOK_AR); reg(PP, TOK_EN, platform="android", lang="en")
st, body = call("POST", "/rest/v1/rpc/set_push_config", AD, body={"p_url": "http://evil", "p_secret": "x"})
check("PUSH: nobody sets the push address through the API", st >= 400, (st, body))

# push is OFF until it is set: nothing is sent
PUSHED.clear()
sql(f"select public._notify_citizen('{ME}', 'announcement', '{{\"title\": \"Off {TAG}\", \"body\": \"x\"}}'::jsonb)")
time.sleep(3)
check("PUSH: not set up -> nothing is sent, the notification is still saved",
      not PUSHED and sql(f"select count(*) from public.notifications where data->>'title' = 'Off {TAG}'")[1] == "1", PUSHED[:1])

code, out = sql("select public.set_push_config('http://supabase_kong_local-stack:8000/functions/v1/send-push', 'local-push-secret-123')")
check("PUSH: the database owner sets the push address (Vault)", code == 0, out)
PUSHED.clear()
sql(f"select public._notify_citizen('{ME}', 'payment', '{{\"amount\": 1250, \"currency\": \"USD\", \"receipt_number\": \"RCP-PUSH-{TAG}\"}}'::jsonb)")
hits = pushed_until(lambda m: m.get("data", {}).get("kind") == "payment" and m.get("token") in (TOK_AR, TOK_EN))
got = {m["token"]: m for m in hits}
time.sleep(1); got.update({m["token"]: m for m in PUSHED if m.get("data", {}).get("kind") == "payment"})
ar_, en_ = got.get(TOK_AR, {}), got.get(TOK_EN, {})
check("PUSH: a notification is pushed to each of his devices", TOK_AR in got and TOK_EN in got, list(got))
check("PUSH: ... in Arabic on the Arabic device",
      ar_.get("notification", {}).get("title") == "تم استلام دفعة: 1,250 USD"
      and ar_.get("notification", {}).get("body") == f"إيصال RCP-PUSH-{TAG}"
      and ar_.get("webpush", {}).get("notification", {}).get("dir") == "rtl", ar_)
check("PUSH: ... in English on the English device",
      en_.get("notification", {}).get("title") == "Payment received: 1,250 USD"
      and en_.get("notification", {}).get("body") == f"Receipt RCP-PUSH-{TAG}", en_)
check("PUSH: ... it opens the app (link) and is marked urgent",
      ar_.get("webpush", {}).get("fcm_options", {}).get("link") == "http://127.0.0.1:8082/"
      and ar_.get("android", {}).get("priority") == "high", ar_.get("webpush"))
check("PUSH: nobody else's device gets it", all(m["token"] in (TOK_AR, TOK_EN) for m in PUSHED), [m["token"] for m in PUSHED])

# a fee reminder text
PUSHED.clear()
sql(f"select public._notify_citizen('{ME}', 'fee_due_soon', '{{\"fee_name\": \"Waste\", \"year\": 2026, \"month\": 12, \"days\": 2, \"amount\": 10, \"currency\": \"USD\", \"due_date\": \"2026-12-08\", \"household\": true}}'::jsonb)")
hits = pushed_until(lambda m: m.get("token") == TOK_AR and m.get("data", {}).get("kind") == "fee_due_soon")
n = hits[0]["notification"] if hits else {}
check("PUSH: reminder text like the app ('بعد يومين', household)",
      n.get("title") == "يستحق Waste 12/2026 بعد يومين" and "رسم على أسرتك" in n.get("body", ""), n)

# a paper request text
PUSHED.clear()
sql(f"select public._notify_citizen('{ME}', 'service_request', '{{\"title\": \"Residence\", \"status\": \"rejected\", \"note\": \"Wrong name\", \"number\": \"TR-1\"}}'::jsonb)")
hits = pushed_until(lambda m: m.get("token") in (TOK_AR, TOK_EN) and m.get("data", {}).get("kind") == "service_request")
time.sleep(1)
got = {m["token"]: m["notification"] for m in PUSHED if m.get("data", {}).get("kind") == "service_request"}
check("PUSH: paper request text like the app (rejected, with the reason)",
      got.get(TOK_AR, {}).get("title") == "تم رفض طلبك لـResidence" and got.get(TOK_AR, {}).get("body") == "السبب: Wrong name"
      and got.get(TOK_EN, {}).get("title") == "Your request for Residence was rejected", got)

# an announcement to everybody: one call, every device of every account
reg(tok["newbie"], f"newbie-{TAG}-" + "n" * 30, lang="en")
PUSHED.clear()
st, cnt = call("POST", "/rest/v1/rpc/send_announcement", AD, body={"p_title": f"Push all {TAG}", "p_body": "Hello everybody"})
hits = pushed_until(lambda m: m.get("notification", {}).get("title") == f"Push all {TAG}" and m.get("token", "").startswith("newbie-"))
time.sleep(2)
toks = {m["token"] for m in PUSHED if m.get("notification", {}).get("title") == f"Push all {TAG}"}
check("PUSH: an announcement reaches the devices of every account", {TOK_AR, TOK_EN} <= toks and any(t.startswith("newbie-") for t in toks), toks)

# a dead device (app removed) is forgotten
DEAD = f"dead-{TAG}-" + "d" * 30
reg(PP, DEAD)
PUSHED.clear()
sql(f"select public._notify_citizen('{ME}', 'new_bill', '{{\"invoice_number\": \"PUSH-{TAG}\"}}'::jsonb)")
pushed_until(lambda m: m.get("token") == DEAD)
t0 = time.time()
while time.time() - t0 < 10 and sql(f"select count(*) from public.push_devices where token = '{DEAD}'")[1] != "0":
    time.sleep(0.5)
check("PUSH: Firebase says the device is gone -> it is removed",
      sql(f"select count(*) from public.push_devices where token = '{DEAD}'")[1] == "0")
check("PUSH: ... the good devices stay", sql(f"select count(*) from public.push_devices where token in ('{TOK_AR}', '{TOK_EN}')")[1] == "2")

st, body = call("POST", "/functions/v1/send-push", None, body={"ids": [1]})
check("PUSH: the push function refuses calls without the secret", st == 401, (st, body))

st, body = call("POST", "/rest/v1/rpc/unregister_push_device", PP, body={"p_token": TOK_EN})
code, left_ = sql(f"select count(*) from public.push_devices where token = '{TOK_EN}'")
check("PUSH: logout / turn off removes the device", left_ == "0", (st, body, left_))
st, body = call("POST", "/rest/v1/rpc/unregister_push_device", tok["newbie"], body={"p_token": TOK_AR})
check("PUSH: ... nobody removes somebody else's device", sql(f"select count(*) from public.push_devices where token = '{TOK_AR}'")[1] == "1")
sql("select public.set_push_config(null, null)")
PUSHED.clear()
sql(f"select public._notify_citizen('{ME}', 'new_bill', '{{\"invoice_number\": \"OFF-{TAG}\"}}'::jsonb)")
time.sleep(3)
check("PUSH: turned off again -> nothing is sent", not PUSHED, PUSHED[:1])
pass  # the fake server stays up for the sign-up tests (35)

# ---------------------------------------------------------------- paper requests (34)
SV = lambda **kw: first(call("POST", "/rest/v1/services", AD, prefer=R, body={
    "name": kw.get("name"), "category": "Certificates", "price": kw.get("price", 5),
    "currency": kw.get("currency", "USD"), "is_active": kw.get("active", True),
    "can_request": kw.get("can", True), "requirements": kw.get("req")})[1]).get("id")
S_PAID = SV(name=f"Residence {TAG}", price=5, req="Bring your ID card")
S_FREE = SV(name=f"Free paper {TAG}", price=0)
S_LBP = SV(name=f"LBP paper {TAG}", price=150000, currency="LBP")
S_OFF = SV(name=f"Office only {TAG}", can=False)
S_STOP = SV(name=f"Stopped {TAG}", active=False)
ask_paper = lambda token, svc, details=None: call("POST", "/rest/v1/rpc/request_service", token,
                                                  body={"p_service": svc, "p_details": details})
my_reqs = lambda token: call("POST", "/rest/v1/rpc/my_service_requests", token, body={})
req_row = lambda rid: first(call("GET", f"/rest/v1/citizen_transactions?id=eq.{rid}", AD)[1])
sr_notes = lambda: [n for n in (my_notes(PP, "service_request")[1] or [])]

st, rows = call("GET", f"/rest/v1/services?id=eq.{S_PAID}&select=name,price,can_request,requirements", None)
check("SERVREQ: guests see the papers with price and requirements",
      st == 200 and first(rows).get("can_request") is True and first(rows).get("requirements") == "Bring your ID card", (st, rows))
st, body = call("PATCH", f"/rest/v1/services?id=eq.{S_OFF}", PP, body={"can_request": True})
check("SERVREQ: a citizen cannot make a paper requestable",
      sql(f"select can_request from public.services where id = '{S_OFF}'")[1] == "f", (st, body))
st, body = ask_paper(None, S_PAID)
check("SERVREQ: a guest cannot request a paper", st >= 400, (st, body))
st, body = ask_paper(tok["newbie"], S_PAID)
check("SERVREQ: a not-verified account cannot request a paper", st >= 400 and "verified" in str(body), (st, body))
st, body = ask_paper(PP, S_OFF)
check("SERVREQ: a paper the admin did not open for the app is refused", st >= 400 and "cannot be requested" in str(body), (st, body))
st, body = ask_paper(PP, S_STOP)
check("SERVREQ: a stopped paper is refused", st >= 400 and "cannot be requested" in str(body), (st, body))
st, body = ask_paper(PP, S_PAID, "x" * 1001)
check("SERVREQ: details longer than 1000 are refused", st >= 400 and "1000" in str(body), (st, body))
st, body = call("POST", "/rest/v1/citizen_transactions", PP, body={
    "transaction_number": f"T{TAG}-X", "citizen_id": ME, "transaction_type": "x", "title": "x"})
check("SERVREQ: nobody writes transactions directly", st >= 400, (st, body))

st, Q1 = ask_paper(PP, S_PAID, "For the university")
row = req_row(Q1) if isinstance(Q1, str) else {}
check("SERVREQ: a verified citizen requests a paid paper",
      st == 200 and row.get("status") == "pending" and row.get("requested_in_app") is True
      and row.get("citizen_id") == ME and row.get("title") == f"Residence {TAG}"
      and row.get("description") == "For the university" and str(row.get("transaction_number", "")).startswith("TR-"), (st, Q1, row))
bill = first(call("GET", f"/rest/v1/invoices?id=eq.{row.get('invoice_id')}&select=*,invoice_items(*)", AD)[1])
check("SERVREQ: ... a bill for its price is added (5 USD, his, with the service line)",
      num(bill.get("total_amount")) == 5 and bill.get("currency") == "USD" and bill.get("citizen_id") == ME
      and bill.get("status") == "unpaid" and len(bill.get("invoice_items") or []) == 1
      and bill["invoice_items"][0].get("service_id") == S_PAID, bill)
st, body = ask_paper(PP, S_PAID)
check("SERVREQ: one open request per paper", st >= 400 and "already have an open request" in str(body), (st, body))

st, Q2 = ask_paper(PP, S_FREE)
check("SERVREQ: a free paper has no bill", st == 200 and req_row(Q2).get("invoice_id") is None, (st, Q2))
st, Q3 = ask_paper(PP, S_LBP)
b3 = first(call("GET", f"/rest/v1/invoices?id=eq.{req_row(Q3).get('invoice_id')}", AD)[1])
check("SERVREQ: an LBP paper gets an LBP bill (never converted)",
      num(b3.get("total_amount")) == 150000 and b3.get("currency") == "LBP", b3)

st, rows = my_reqs(PP)
mine = {r["id"]: r for r in rows} if st == 200 else {}
check("SERVREQ: he reads his requests with the bill",
      Q1 in mine and mine[Q1].get("invoice_number") == bill.get("invoice_number")
      and num(mine[Q1].get("total_amount")) == 5 and mine[Q1].get("status") == "pending", rows)
check("SERVREQ: ... never the office's internal notes", all("notes" not in r for r in rows), rows[:1])
st, rows = my_reqs(tok["newbie"])
check("SERVREQ: nobody else reads them", st == 200 and rows == [], (st, rows))

# the admin moves it on -> notified
sql("delete from public.notifications where kind = 'service_request'")
st, _ = call("PATCH", f"/rest/v1/citizen_transactions?id=eq.{Q1}", AD, body={"status": "processing"})
n = sr_notes()
check("SERVREQ: processing -> the citizen is notified",
      n and n[0]["data"]["status"] == "processing" and n[0]["data"]["title"] == f"Residence {TAG}", n[:1])
st, body = call("POST", "/rest/v1/rpc/cancel_my_service_request", PP, body={"p_id": Q1})
check("SERVREQ: he cannot cancel once the office started", st >= 400 and "cannot be cancelled" in str(body), (st, body))
call("PATCH", f"/rest/v1/citizen_transactions?id=eq.{Q1}", AD, body={"status": "approved"})
call("PATCH", f"/rest/v1/citizen_transactions?id=eq.{Q1}", AD, body={"status": "completed", "status_note": "Ready at the office"})
n = sr_notes()
check("SERVREQ: completed -> notified with the note",
      n and n[0]["data"]["status"] == "completed" and n[0]["data"]["note"] == "Ready at the office", n[:1])
check("SERVREQ: ... the bill is kept (the paper was given)",
      first(call("GET", f"/rest/v1/invoices?id=eq.{bill.get('id')}", AD)[1]).get("status") == "unpaid")

# rejected by the admin -> bill cancelled
st, body = call("PATCH", f"/rest/v1/citizen_transactions?id=eq.{Q3}", AD, body={"status": "rejected", "status_note": "Not registered in Sweissa"})
b3 = first(call("GET", f"/rest/v1/invoices?id=eq.{b3.get('id')}", AD)[1])
n = sr_notes()
check("SERVREQ: rejected -> the unpaid bill is cancelled",
      st in (200, 204) and b3.get("status") == "cancelled" and b3.get("cancel_reason") == "The request was rejected.", (st, body, b3))
check("SERVREQ: ... and he is notified with the reason",
      n and n[0]["data"]["status"] == "rejected" and n[0]["data"]["note"] == "Not registered in Sweissa", n[:1])

# reopened by the admin -> a new bill (the old one stays cancelled)
call("PATCH", f"/rest/v1/citizen_transactions?id=eq.{Q3}", AD, body={"status": "processing"})
nb = req_row(Q3).get("invoice_id")
b3n = first(call("GET", f"/rest/v1/invoices?id=eq.{nb}", AD)[1])
check("SERVREQ: reopened -> a new unpaid bill at the price (150,000 LBP)",
      nb and nb != b3.get("id") and b3n.get("status") == "unpaid" and num(b3n.get("total_amount")) == 150000
      and b3n.get("currency") == "LBP", (nb, b3n))
check("SERVREQ: ... the old bill stays cancelled",
      first(call("GET", f"/rest/v1/invoices?id=eq.{b3.get('id')}", AD)[1]).get("status") == "cancelled")
call("PATCH", f"/rest/v1/citizen_transactions?id=eq.{Q3}", AD, body={"status": "rejected", "status_note": "Not registered in Sweissa"})

# cancelled by him while pending
st, Q4 = ask_paper(PP, S_PAID, "again")
b4 = req_row(Q4).get("invoice_id")
st, body = call("POST", "/rest/v1/rpc/cancel_my_service_request", tok["newbie"], body={"p_id": Q4})
check("SERVREQ: nobody cancels somebody else's request", st >= 400 and req_row(Q4).get("status") == "pending", (st, body))
cnt_before = len(sr_notes())
st, body = call("POST", "/rest/v1/rpc/cancel_my_service_request", PP, body={"p_id": Q4})
r4 = req_row(Q4)
check("SERVREQ: he cancels his pending request",
      st in (200, 204) and r4.get("status") == "rejected" and r4.get("cancelled_by_citizen") is True
      and r4.get("status_note") == "Cancelled by the citizen.", (st, body, r4))
check("SERVREQ: ... its bill is cancelled and he is not notified about his own action",
      first(call("GET", f"/rest/v1/invoices?id=eq.{b4}", AD)[1]).get("status") == "cancelled"
      and len(sr_notes()) == cnt_before)
call("PATCH", f"/rest/v1/citizen_transactions?id=eq.{Q4}", AD, body={"status": "pending"})
check("SERVREQ: reopened by the admin -> no longer 'cancelled by the citizen'", req_row(Q4).get("cancelled_by_citizen") is False)

# a paid bill is never cancelled by a rejection
st, Q5 = ask_paper(PP, S_LBP)
b5 = req_row(Q5).get("invoice_id")
call("POST", "/rest/v1/payments", AD, prefer=R, body={"invoice_id": b5, "amount": 50000, "currency": "LBP", "payment_method": "cash"})
call("PATCH", f"/rest/v1/citizen_transactions?id=eq.{Q5}", AD, body={"status": "rejected", "status_note": "Wrong paper"})
check("SERVREQ: a bill with a payment is not cancelled automatically",
      first(call("GET", f"/rest/v1/invoices?id=eq.{b5}", AD)[1]).get("status") == "partially_paid")

# (the requests above count in the 5 a day: start a fresh day)
sql(f"update public.citizen_transactions set created_at = created_at - interval '2 days' where citizen_id = '{ME}' and requested_in_app")
# files (photos / PDF) with the request
UID = ids["citizen"]
pdf = b"%PDF-1.4\n" + b"0" * 200
F1 = f"paper-requests/{UID}/{PTAG}-id.png"
F2 = f"paper-requests/{UID}/{PTAG}-old.pdf"
st1, b1 = upload(PP, "private-files", F1, png, "image/png")
st2, b2 = upload(PP, "private-files", F2, pdf, "application/pdf")
check("SERVREQ: a verified citizen uploads a photo and a PDF in his folder", st1 in (200, 201) and st2 in (200, 201), (st1, b1, st2, b2))
st, body = upload(PP, "private-files", f"paper-requests/{ids['newbie']}/{PTAG}.png", png, "image/png")
check("SERVREQ: ... not in somebody else's folder", st >= 400, (st, body))
st, body = upload(tok["newbie"], "private-files", f"paper-requests/{ids['newbie']}/{PTAG}.png", png, "image/png")
check("SERVREQ: a not-verified account cannot upload request files", st >= 400, (st, body))
st, body = upload(PP, "private-files", f"paper-requests/{UID}/{PTAG}.exe", png, "application/octet-stream")
check("SERVREQ: only photos / PDF", st >= 400, (st, body))
ask_full = lambda token, svc, **kw: call("POST", "/rest/v1/rpc/request_service", token, body={"p_service": svc, **kw})
st, body = ask_full(PP, S_FREE, p_files=[f"private-files/paper-requests/{ids['newbie']}/x.png"])
check("SERVREQ: a file outside his folder is refused", st >= 400 and "could not be found" in str(body), (st, body))
st, body = ask_full(PP, S_FREE, p_files=[f"private-files/paper-requests/{UID}/missing.png"])
check("SERVREQ: a file that was never uploaded is refused", st >= 400 and "could not be found" in str(body), (st, body))
st, body = ask_full(PP, S_FREE, p_files=[f"private-files/{F1}"] * 2)
check("SERVREQ: the same file twice is refused", st >= 400 and "twice" in str(body), (st, body))
st, body = ask_full(PP, S_FREE, p_files=[f"private-files/paper-requests/{UID}/{i}.png" for i in range(6)])
check("SERVREQ: at most 5 files", st >= 400 and "at most 5" in str(body), (st, body))
sql(f"update public.citizen_transactions set status = 'rejected', status_note = 'x' where id = '{Q2}'")
st, QF = ask_full(PP, S_FREE, p_files=[f"private-files/{F1}", f"private-files/{F2}"])
check("SERVREQ: request with 2 files -> saved on the request",
      st == 200 and req_row(QF).get("attachments") == [f"private-files/{F1}", f"private-files/{F2}"], (st, QF))
mine = {r["id"]: r for r in my_reqs(PP)[1]}
check("SERVREQ: ... he sees his files in his requests", len(mine.get(str(QF), {}).get("attachments") or []) == 2, mine.get(str(QF)))
st, _ = fetch(f"/storage/v1/object/private-files/{F1}", AD)
check("SERVREQ: ... the admin can open them", st == 200, st)
st, _ = fetch(f"/storage/v1/object/private-files/{F1}", tok["newbie"])
check("SERVREQ: ... nobody else can", st >= 400, st)
sql(f"update public.citizen_transactions set status = 'rejected', status_note = 'x' where id = '{QF}'")

# (the requests above count in the 5 a day: start a fresh day)
sql(f"update public.citizen_transactions set created_at = created_at - interval '2 days' where citizen_id = '{ME}' and requested_in_app")
# for somebody else
old_hh = sql(f"select coalesce(household_id::text, '') from public.citizens where id = '{ME}'")[1]
# his own household (made by an earlier section) or a new one
HH = old_hh or sql(f"insert into public.households (household_number) values ('T{TAG}-SR') returning id")[1].splitlines()[0]
sql(f"update public.citizens set household_id = '{HH}' where id = '{ME}'")
KID = sql(f"insert into public.citizens (full_name, household_id, household_role) values ('Kid {TAG}', '{HH}', 'child') returning id")[1].splitlines()[0]
STRANGER = sql(f"insert into public.citizens (full_name) values ('Stranger {TAG}') returning id")[1].splitlines()[0]
st, rows = call("POST", "/rest/v1/rpc/my_household_choices", PP, body={})
check("SERVREQ: he sees the other members of his household (not himself)",
      st == 200 and f"Kid {TAG}" in [r["full_name"] for r in rows] and all(r["id"] != ME for r in rows), (st, rows))
st, rows = call("POST", "/rest/v1/rpc/my_household_choices", tok["newbie"], body={})
check("SERVREQ: ... a not-verified account sees nobody", st == 200 and rows == [], (st, rows))
st, body = ask_full(PP, S_PAID, p_for_citizen=STRANGER)
check("SERVREQ: not for a person outside his household", st >= 400 and "not in your household" in str(body), (st, body))
st, body = ask_full(PP, S_PAID, p_for_name="Ali Hassan")
check("SERVREQ: someone else needs the relationship too", st >= 400 and "related" in str(body), (st, body))
st, body = ask_full(PP, S_PAID, p_for_citizen=KID, p_for_name="Ali Hassan", p_for_relation="cousin")
check("SERVREQ: not both a household member and a typed name", st >= 400 and "Choose who" in str(body), (st, body))
st, QK = ask_full(PP, S_PAID, p_for_citizen=KID)
st2, QO = ask_full(PP, S_PAID, p_for_name="  Ali   Hassan ", p_for_relation="Cousin")
check("SERVREQ: the same paper for his son and for his cousin (and still his own open one)",
      st == 200 and st2 == 200, (st, QK, st2, QO))
st, body = ask_full(PP, S_PAID, p_for_citizen=KID)
check("SERVREQ: ... but one open request per person", st >= 400 and "already have an open request" in str(body), (st, body))
mine = {r["id"]: r for r in my_reqs(PP)[1]}
check("SERVREQ: his list says who each one is for",
      mine.get(str(QK), {}).get("for_name") == f"Kid {TAG}" and mine.get(str(QK), {}).get("for_relation") == "child"
      and mine.get(str(QO), {}).get("for_name") == "Ali Hassan" and mine.get(str(QO), {}).get("for_relation") == "Cousin", (QK, QO))
bk = first(call("GET", f"/rest/v1/invoices?id=eq.{req_row(QK).get('invoice_id')}", AD)[1])
check("SERVREQ: ... the bill is his, and says who it is for",
      bk.get("citizen_id") == ME and f"Kid {TAG}" in str(bk.get("description")), bk)
sql("delete from public.notifications where kind = 'service_request'")
call("PATCH", f"/rest/v1/citizen_transactions?id=eq.{QO}", AD, body={"status": "processing"})
n = sr_notes()
check("SERVREQ: the notification says who it is for", n and n[0]["data"].get("for") == "Ali Hassan", n[:1])
sql(f"update public.citizen_transactions set status = 'rejected', status_note = 'x' where id in ('{QK}', '{QO}')")
sql(f"update public.citizens set household_id = {('null' if not old_hh else repr(old_hh))} where id = '{ME}'")
sql(f"delete from public.citizen_transactions where for_citizen_id in ('{KID}', '{STRANGER}')")
sql(f"delete from public.citizens where id in ('{KID}', '{STRANGER}')")
if not old_hh:
    sql(f"delete from public.households where id = '{HH}'")

# 5 a day
sql(f"update public.citizen_transactions set status = 'rejected', status_note = 'x' where citizen_id = '{ME}' and requested_in_app")
for i in range(5 - int(sql(f"select count(*) from public.citizen_transactions where citizen_id = '{ME}' and requested_in_app and created_at > now() - interval '24 hours'")[1])):
    ask_paper(PP, S_FREE); sql(f"update public.citizen_transactions set status = 'rejected', status_note = 'x' where citizen_id = '{ME}' and requested_in_app")
st, body = ask_paper(PP, S_FREE)
check("SERVREQ: at most 5 requests a day", st >= 400 and "Too many" in str(body), (st, body))

# tidy
sql(f"delete from public.citizen_transactions where citizen_id = '{ME}' and requested_in_app")
sql(f"delete from public.payments where invoice_id in (select invoice_id from public.invoice_items where service_id in (select id from public.services where name like '%{TAG}'))")
sql(f"delete from public.invoices where id in (select invoice_id from public.invoice_items where service_id in (select id from public.services where name like '%{TAG}'))")
sql(f"delete from public.services where name like '%{TAG}'")
sql("delete from public.notifications where kind = 'service_request'")

# ---------------------------------------------------------------- WhatsApp sign-up (35)
def su_clean():
    sql(OVERRIDE.format("delete from auth.users where email like '9617100909_@app.local';"))
    sql("delete from private.phone_codes where phone like '9617100909_' or phone like '96171009333'")
su_clean()
def su(**body):
    return call("POST", "/functions/v1/signup", None, body=body)
def wa_code(phone_intl, limit=15):
    t0 = time.time()
    while time.time() - t0 < limit:
        hits = [m for m in WA if m.get("chatId") == f"{phone_intl}@c.us"]
        if hits:
            import re as _re
            m = _re.search(r"\b(\d{6})\b", hits[-1].get("message", ""))
            return m.group(1) if m else None
        time.sleep(0.3)
    return None

st, body = su(action="send_code", phone="12")
check("SIGNUP: a wrong number is refused", st == 400 and body.get("error") == "bad_phone", (st, body))
st, body = su(action="send_code", phone=PHONES["citizen"])
check("SIGNUP: a number that has an account gets 'log in instead'",
      st == 400 and body.get("error") == "has_account", (st, body))
st, body = su(action="send_code", phone="71 009 091")
code1 = wa_code("96171009091")
check("SIGNUP: the code is sent on WhatsApp to the international number",
      st == 200 and code1 is not None, (st, body, WA[-1:] if WA else None))
check("SIGNUP: the WhatsApp message is in Arabic and English",
      any("السويسة" in m.get("message", "") and "Sweissa" in m.get("message", "") for m in WA), WA[-1:])
st, body = su(action="send_code", phone="71009091")
check("SIGNUP: a new code only after a minute", st == 429 and body.get("error") == "wait", (st, body))
code, plain = sql(f"select count(*) from private.phone_codes where phone = '96171009091' and code_hash = '{code1}'")
check("SIGNUP: only a hash of the code is kept", plain == "0", plain)
st, body = call("POST", "/rest/v1/rpc/phone_code_issue", None, body={"p_phone": "71009092", "p_purpose": "signup"})
check("SIGNUP: a guest cannot make codes himself", st >= 400, (st, body))
st, body = call("POST", "/rest/v1/rpc/phone_code_check", tok["citizen"],
                body={"p_phone": "71009091", "p_purpose": "signup", "p_code": "000000"})
check("SIGNUP: a user cannot check codes himself", st >= 400, (st, body))
st, body = su(action="send_code", phone="71009099")
check("SIGNUP: a number not on WhatsApp gets a clear answer",
      st == 400 and body.get("error") == "not_whatsapp", (st, body))

good = dict(action="create_account", phone="71009091", full_name="Nadia Signup", password="Signup-2026")
st, body = su(**{**good, "code": code1, "password": "short"})
check("SIGNUP: a short password is refused", st == 400 and body.get("error") == "bad_password", (st, body))
st, body = su(**{**good, "code": code1, "full_name": " a "})
check("SIGNUP: a name is needed", st == 400 and body.get("error") == "bad_name", (st, body))
wrong = "000000" if code1 != "000000" else "111111"
st, body = su(**{**good, "code": wrong})
check("SIGNUP: a wrong code is refused", st == 400 and body.get("error") == "wrong_code", (st, body))
st, body = su(**{**good, "code": code1})
check("SIGNUP: the right code creates the account", st == 200 and body.get("ok") is True, (st, body))
st, t = call("POST", "/auth/v1/token?grant_type=password",
             body={"email": "96171009091@app.local", "password": "Signup-2026"})
NT = t.get("access_token") if st == 200 else None
NUID = (t.get("user") or {}).get("id") if st == 200 else None
check("SIGNUP: he logs in with his number and password", NT is not None, (st, t))
code, row = sql("select p.role || '|' || p.awaiting_approval || '|' || p.must_change_password || '|' || p.is_active "
                "from public.profiles p join auth.users u on u.id = p.id where u.email = '96171009091@app.local'")
check("SIGNUP: the account is a user that waits for the admin", row == "user|true|false|true", row)
st, body = call("POST", "/rest/v1/rpc/login_email", None, body={"p_phone": "71 009 091"})
check("SIGNUP: he can log in with the local form of the number", body == "96171009091@app.local", (st, body))
st, body = su(**{**good, "code": code1})
check("SIGNUP: a code works only once", st == 400 and body.get("error") in ("expired_code", "has_account"), (st, body))
st, body = su(action="send_code", phone="71009091")
check("SIGNUP: no second sign-up for the same number", st == 400 and body.get("error") == "has_account", (st, body))
st, body = call("POST", "/rest/v1/rpc/is_ready_user", NT, body={})
check("SIGNUP: a waiting account is not a ready user", st == 200 and body is False, (st, body))
st, body = call("POST", "/rest/v1/rpc/my_citizen_record", NT, body={})
check("SIGNUP: a waiting account sees no citizen record", st == 200 and body == [], (st, body))

# 5 wrong tries, then even the right code is refused
su(action="send_code", phone="71009092")
code2 = wa_code("96171009092")
bad2 = "000000" if code2 != "000000" else "111111"
for _ in range(4):
    su(action="create_account", phone="71009092", code=bad2, full_name="Try Five", password="Signup-2026")
st, body = su(action="create_account", phone="71009092", code=bad2, full_name="Try Five", password="Signup-2026")
check("SIGNUP: the 5th wrong code blocks the code", body.get("error") == "too_many_tries", (st, body))
st, body = su(action="create_account", phone="71009092", code=code2, full_name="Try Five", password="Signup-2026")
check("SIGNUP: after 5 wrong codes the right one does not work", st == 400 and body.get("error") == "too_many_tries", (st, body))
code, n = sql("select count(*) from auth.users where email = '96171009092@app.local'")
check("SIGNUP: no account was made", n == "0", n)
# an old code
sql("update private.phone_codes set created_at = now() - interval '2 minutes' where phone = '96171009092'")
su(action="send_code", phone="71009092")
code3 = wa_code("96171009092")
time.sleep(0.5)
code3 = wa_code("96171009092")
sql("update private.phone_codes set expires_at = now() - interval '1 second' where phone = '96171009092' and used_at is null")
st, body = su(action="create_account", phone="71009092", code=code3, full_name="Try Five", password="Signup-2026")
check("SIGNUP: an expired code is refused", st == 400 and body.get("error") == "expired_code", (st, body))
# 5 codes a day
sql("insert into private.phone_codes (phone, purpose, code_hash, created_at, expires_at, used_at) "
    "select '96171009333', 'signup', 'x', now() - interval '2 hours', now(), now() from generate_series(1, 5)")
code, out = sql("select public.phone_code_issue('71009333', 'signup', null)")
check("SIGNUP: at most 5 codes a day for a number", code != 0 and "Too many codes" in out, out)
# 20 codes an hour from one connection
sql("insert into private.phone_codes (phone, purpose, code_hash, ip, created_at, expires_at, used_at) "
    "select '96171009' || (100 + g), 'signup', 'x', '10.9.9.9', now() - interval '5 minutes', now(), now() from generate_series(1, 20) g")
code, out = sql("select public.phone_code_issue('71009094', 'signup', '10.9.9.9')")
check("SIGNUP: at most 20 codes an hour from one connection", code != 0 and "Too many codes from this connection" in out, out)
sql("delete from private.phone_codes where ip = '10.9.9.9'")

# the account request, with the photo of his ID card
REQ_BODY = {"full_name": "Nadia Signup", "father_name": "Fadi", "mother_name": "Mona",
            "date_of_birth": "1990-05-04", "gender": "female", "national_id": "778899",
            "address": "Main street", "neighborhood": "North"}
st, body = upload(NT, "private-files", f"account-requests/{ids['citizen']}/x.jpg", b"\xff\xd8\xff", "image/jpeg")
check("SIGNUP: he cannot upload into someone else's folder", st >= 400, (st, body))
st, body = upload(tok["citizen"], "private-files", f"account-requests/{ids['citizen']}/x.jpg", b"\xff\xd8\xff", "image/jpeg")
check("SIGNUP: an account that does not wait cannot upload an ID photo", st >= 400, (st, body))
st, body = upload(NT, "private-files", f"account-requests/{NUID}/id.pdf", b"%PDF-1.4", "application/pdf")
check("SIGNUP: the ID photo must be an image", st >= 400, (st, body))
st, body = upload(NT, "private-files", f"account-requests/{NUID}/id.jpg", b"\xff\xd8\xff\xe0", "image/jpeg")
check("SIGNUP: he uploads the photo of his ID", st in (200, 201), (st, body))
st, body = call("POST", "/rest/v1/account_requests", NT, prefer=R,
                body={**REQ_BODY, "id_photo": "private-files/paper-requests/x/y.jpg"})
check("SIGNUP: the request cannot point at another file", st >= 400 and "photo" in str(body), (st, body))
st, body = call("POST", "/rest/v1/account_requests", NT, prefer=R,
                body={**REQ_BODY, "id_photo": f"private-files/account-requests/{NUID}/missing.jpg"})
check("SIGNUP: the request cannot point at a photo that is not there", st >= 400, (st, body))
st, rows = call("POST", "/rest/v1/account_requests", NT, prefer=R,
                body={**REQ_BODY, "id_photo": f"private-files/account-requests/{NUID}/id.jpg", "phone": "70000002"})
NREQ = first(rows)
check("SIGNUP: he sends his request; the phone is his own, not typed",
      st == 201 and NREQ.get("status") == "pending" and NREQ.get("phone") == "96171009091", (st, rows))
st, rows = call("PATCH", f"/rest/v1/account_requests?id=eq.{NREQ.get('id')}", NT, prefer=R, body={"father_name": "X"})
check("SIGNUP: he cannot change it while it waits", st >= 400 or rows == [], (st, rows))
st, body = call("POST", "/rest/v1/rpc/account_request_ask_info", AD,
                body={"p_request": NREQ.get("id"), "p_note": "Add your mother's full name"})
st, rows = call("PATCH", f"/rest/v1/account_requests?id=eq.{NREQ.get('id')}", NT, prefer=R,
                body={"mother_name": "Mona Haddad"})
check("SIGNUP: after 'needs info' he completes it and it waits again",
      st == 200 and first(rows).get("status") == "pending" and first(rows).get("mother_name") == "Mona Haddad", (st, rows))
NCIT = new_citizen(f"Nadia Signup {TAG}")
st, body = call("POST", "/rest/v1/rpc/account_request_link", AD,
                body={"p_request": NREQ.get("id"), "p_citizen": NCIT["id"]})
code, row = sql("select p.awaiting_approval from public.profiles p join auth.users u on u.id = p.id "
                "where u.email = '96171009091@app.local'")
st2, body2 = call("POST", "/rest/v1/rpc/is_ready_user", NT, body={})
check("SIGNUP: the admin accepts him: linked and ready", st == 200 and row == "f" and body2 is True, (st, body, row, body2))
code, kinds = sql(f"select string_agg(data->>'status', ',' order by created_at) from public.notifications "
                  f"where kind = 'request_status' and profile_id = '{NUID}'")
check("SIGNUP: he is told about 'needs info' and 'approved'", kinds == "needs_info,approved", kinds)

# ---------------------------------------------------------------- forgot password (35)
st, body = su(action="send_code", phone="71009098", purpose="reset")
check("RESET: a number without an account gets 'create an account'",
      st == 400 and body.get("error") == "no_account", (st, body))
st, body = su(action="send_code", phone=PHONES["admin"], purpose="reset")
check("RESET: never for the administrator's account", st == 400 and body.get("error") == "not_allowed", (st, body))
code, n = sql("select count(*) from private.phone_codes where phone in ('96171009098', '9617" + PHONES["admin"][1:] + "', '961" + PHONES["admin"] + "')")
check("RESET: no code is made for them", n == "0", n)
st, old = call("POST", "/auth/v1/token?grant_type=password",
               body={"email": "96171009091@app.local", "password": "Signup-2026"})
OLD_RT = old.get("refresh_token") if st == 200 else None
sql(OVERRIDE.format(f"update public.profiles set must_change_password = true where id = '{NUID}';"))
n_before = len(WA)
st, body = su(action="send_code", phone="71 009 091", purpose="reset")
rcode = wa_code("96171009091")
check("RESET: the code is sent on WhatsApp", st == 200 and len(WA) > n_before and rcode is not None, (st, body))
check("RESET: the message says it is a password reset", "password reset" in WA[-1].get("message", ""), WA[-1:])
st, body = su(action="create_account", phone="71009091", code=rcode, full_name="Nadia Again", password="Signup-2026")
check("RESET: a reset code cannot create an account", st == 400, (st, body))
st, body = su(action="reset_password", phone="71009091", code=rcode, password="short")
check("RESET: a short password is refused", st == 400 and body.get("error") == "bad_password", (st, body))
wrong = "000000" if rcode != "000000" else "111111"
st, body = su(action="reset_password", phone="71009091", code=wrong, password="Reset-2027")
check("RESET: a wrong code is refused", st == 400 and body.get("error") == "wrong_code", (st, body))
st, body = su(action="reset_password", phone="71009091", code=rcode, password="Reset-2027")
check("RESET: the right code sets the new password", st == 200 and body.get("ok") is True, (st, body))
check("RESET: the old password no longer works", login("96171009091", "Signup-2026") is None)
check("RESET: the new password works", login("96171009091", "Reset-2027") is not None)
st, body = call("POST", "/auth/v1/token?grant_type=refresh_token", body={"refresh_token": OLD_RT})
check("RESET: phones logged in with the old password are logged out", st >= 400, (st, body))
code, mc = sql(f"select must_change_password from public.profiles where id = '{NUID}'")
check("RESET: his own password now: no 'must change' reminder", mc == "f", mc)
st, body = su(action="reset_password", phone="71009091", code=rcode, password="Reset-2028")
check("RESET: a code works only once", st == 400 and body.get("error") == "expired_code", (st, body))
# the admin account cannot be reset even with a code made before (checked again)
code, out = sql(f"select public.phone_reset_account('{PHONES['admin']}') is null")
check("RESET: the admin's account is never returned for a reset", out == "t", out)

# tidy
sql(f"delete from storage.objects where bucket_id = 'private-files' and name like 'account-requests/{NUID}/%'")
sql(OVERRIDE.format(f"update public.citizens set profile_id = null where id = '{NCIT['id']}';"))
sql(f"update public.citizens set archived_at = now(), archive_reason = 'test data' where id = '{NCIT['id']}'")
su_clean()

# ---------------------------------------------------------------- device move (36)
CUID = ids["citizen"]
DM_PHONES = "('96170000002', '96170000001', '96170000003', '96171009097')"
code, saved_dev = sql(f"select coalesce(device_id, '') || '|' || coalesce(device_name, '') from public.profiles where id = '{CUID}'")
def dm_clean():
    sql(f"delete from public.device_moves where user_id = '{CUID}'")
    sql(f"delete from private.phone_codes where phone in {DM_PHONES}")
def dm(uid, dev, name="Test phone", token=None):
    return call("POST", "/rest/v1/rpc/device_move", token, body={"p_user": uid, "p_device_id": dev, "p_device_name": name},
                apikey=None if token else SERVICE)
def dcode(phone, token=None):
    return call("POST", "/rest/v1/rpc/phone_code_issue", token, body={"p_phone": phone, "p_purpose": "device"},
                apikey=None if token else SERVICE)
def dev_of(uid):
    return sql(f"select device_id from public.profiles where id = '{uid}'")[1]
def moves():
    return int(sql(f"select count(*) from public.device_moves where user_id = '{CUID}'")[1])
dm_clean()
sql(f"update public.profiles set device_id = 'dev-A', device_name = 'Phone A', device_bound_at = now() where id = '{CUID}'")

st, c1 = dcode("70000002")
check("DEVICE: the server makes a 'device' code for an account's number",
      st == 200 and isinstance(c1, str) and len(c1) == 6, (st, c1))
code, out = sql("select purpose from private.phone_codes where phone = '96170000002' order by id desc limit 1")
check("DEVICE: the code is stored as a 'device' code", out == "device", out)
st, ok = call("POST", "/rest/v1/rpc/phone_code_check", apikey=SERVICE,
              body={"p_phone": "70000002", "p_purpose": "device", "p_code": c1})
check("DEVICE: the code is checked like the others", st == 200 and ok == "ok", (st, ok))
st, body = call("POST", "/rest/v1/rpc/phone_code_check", apikey=SERVICE,
                body={"p_phone": "70000002", "p_purpose": "reset", "p_code": c1})
check("DEVICE: a device code is not a password reset code", body != "ok", (st, body))
st, body = dcode(PHONES["admin"])
check("DEVICE: never for the administrator's account", st >= 400 and "cannot be moved" in str(body), (st, body))
st, body = dcode("71009097")
check("DEVICE: a number without an account is refused", st >= 400 and "No account" in str(body), (st, body))
st, body = dcode(PHONES["frozen_citizen"])
check("DEVICE: a frozen account is refused", st >= 400 and "frozen" in str(body), (st, body))
code, n = sql("select count(*) from private.phone_codes where phone in ('96170000001', '96170000003', '96171009097')")
check("DEVICE: no code is made for them", n == "0", n)

st, out = dm(CUID, "dev-B", "Phone B")
check("DEVICE: the move links the new device", st == 200 and out == "ok" and dev_of(CUID) == "dev-B", (st, out, dev_of(CUID)))
code, out = sql(f"select from_device_id || '>' || to_device_id || '|' || to_device_name from public.device_moves where user_id = '{CUID}'")
check("DEVICE: the move is logged (from, to, name)", out == "dev-A>dev-B|Phone B", out)
st, out = rpc("check_device", tok["citizen"], p_device_id="dev-A")
check("DEVICE: the old device is now 'other device' (logged out)", out == "other_device", (st, out))
st, out = rpc("check_device", tok["citizen"], p_device_id="dev-B")
check("DEVICE: the new device works", out == "ok", (st, out))
st, out = dm(CUID, "dev-B", "Phone B")
check("DEVICE: moving to the same device changes nothing", out == "same" and moves() == 1, (st, out, moves()))

dm(CUID, "dev-C"); st, out = dm(CUID, "dev-D")
check("DEVICE: 3 moves in 30 days are allowed", out == "ok" and moves() == 3, (st, out, moves()))
st, out = dm(CUID, "dev-E")
check("DEVICE: the 4th move in 30 days is refused", out == "limit" and dev_of(CUID) == "dev-D", (st, out))
st, body = dcode("70000002")
check("DEVICE: after 3 moves no code is sent (contact the administration)",
      st >= 400 and "3 times in 30 days" in str(body), (st, body))
sql(f"update public.device_moves set moved_at = now() - interval '31 days' where user_id = '{CUID}'")
st, out = dm(CUID, "dev-E")
check("DEVICE: moves older than 30 days no longer count", out == "ok", (st, out))
n_before = moves()
rpc("admin_reset_device", tok["admin"], p_user_id=CUID)
check("DEVICE: the admin's 'Reset device' is not counted as a move",
      moves() == n_before and dev_of(CUID) == "", (moves(), dev_of(CUID)))

st, out = dm(ids["admin"], "dev-X")
check("DEVICE: the administrator's account is never moved", out == "not_allowed", (st, out))
st, out = dm(ids["frozen_citizen"], "dev-X")
check("DEVICE: a frozen account is not moved", out == "frozen", (st, out))
st, out = dm("00000000-0000-0000-0000-000000000000", "dev-X")
check("DEVICE: an unknown account is not moved", out == "no_profile", (st, out))
st, out = dm(CUID, "  ")
check("DEVICE: an empty device id is refused", st >= 400, (st, out))

st, out = dm(CUID, "dev-HACK", token=tok["citizen"])
check("DEVICE: a citizen cannot move an account himself", st >= 400 and dev_of(CUID) != "dev-HACK", (st, out))
st, out = dm(CUID, "dev-HACK", token=tok["admin"])
check("DEVICE: the admin's app cannot call the move either", st >= 400 and dev_of(CUID) != "dev-HACK", (st, out))
st, out = call("POST", "/rest/v1/rpc/device_move", body={"p_user": CUID, "p_device_id": "dev-HACK"})
check("DEVICE: a guest cannot move an account", st >= 400, (st, out))
st, out = dcode("70000002", token=tok["citizen"])
check("DEVICE: a citizen cannot make device codes", st >= 400, (st, out))
st, rows = call("GET", f"/rest/v1/device_moves?user_id=eq.{CUID}", tok["citizen"])
check("DEVICE: a citizen cannot read the move log", st == 200 and rows == [], (st, rows))
st, rows = call("GET", f"/rest/v1/device_moves?user_id=eq.{CUID}", tok["admin"])
check("DEVICE: the admin reads the move log", st == 200 and isinstance(rows, list) and len(rows) == n_before, (st, rows))
st, out = call("POST", "/rest/v1/device_moves", tok["admin"],
               body={"user_id": CUID, "to_device_id": "dev-FAKE"})
check("DEVICE: nobody writes the move log by hand", st >= 400, (st, out))

# ---- the Edge Function (signup): send the code, move the device
dm_clean()
sql(f"update public.profiles set device_id = 'dev-OLD', device_name = 'Old phone' where id = '{CUID}'")
s_old = login_full(PHONES["citizen"])
s_new = login_full(PHONES["citizen"])
def sud(token, **body):
    return call("POST", "/functions/v1/signup", token, body=body)
n_before = len(WA)
st, body = su(action="send_code", purpose="device", phone=PHONES["citizen"])
check("DEVICE FN: a guest cannot ask for a device code", st == 401 and body.get("error") == "not_logged_in", (st, body))
st, body = sud("not-a-token", action="send_code", purpose="device")
check("DEVICE FN: a fake login is refused", st == 401 and body.get("error") == "not_logged_in", (st, body))
st, body = su(action="move_device", code="123456", device_id="dev-X")
check("DEVICE FN: a guest cannot move a device", st == 401 and body.get("error") == "not_logged_in", (st, body))
check("DEVICE FN: nothing was sent for them", len(WA) == n_before, WA[n_before:])

st, body = sud(s_new.get("access_token"), action="send_code", purpose="device", phone="71009097")
dcode_wa = wa_code("96170000002")
check("DEVICE FN: the code goes to the ACCOUNT's own WhatsApp (the typed number is ignored)",
      st == 200 and dcode_wa is not None and not any(m.get("chatId", "").startswith("96171009097") for m in WA[n_before:]),
      (st, body, WA[n_before:]))
check("DEVICE FN: the message says it is a new device code", "new device" in WA[-1].get("message", ""), WA[-1:])
st, body = sud(s_new.get("access_token"), action="move_device", code=dcode_wa, device_id="")
check("DEVICE FN: a missing device id is refused", st == 400 and body.get("error") == "bad_device", (st, body))
wrong = "000000" if dcode_wa != "000000" else "111111"
st, body = sud(s_new.get("access_token"), action="move_device", code=wrong, device_id="dev-NEW")
check("DEVICE FN: a wrong code is refused, nothing moves",
      st == 400 and body.get("error") == "wrong_code" and dev_of(CUID) == "dev-OLD", (st, body))
st, body = sud(s_new.get("access_token"), action="move_device", code=dcode_wa, device_id="dev-NEW", device_name="New browser")
check("DEVICE FN: the right code moves the account to this device",
      st == 200 and body.get("ok") is True and dev_of(CUID) == "dev-NEW", (st, body, dev_of(CUID)))
code, out = sql(f"select from_device_name || '>' || to_device_name from public.device_moves where user_id = '{CUID}'")
check("DEVICE FN: the move is logged", out == "Old phone>New browser", out)
check("DEVICE FN: the old device is logged out (cannot renew its login)",
      refresh(s_old.get("refresh_token")) >= 400)
check("DEVICE FN: the new device stays logged in", refresh(s_new.get("refresh_token")) == 200)
st, body = sud(s_new.get("access_token"), action="move_device", code=dcode_wa, device_id="dev-OTHER")
check("DEVICE FN: a code works only once", st == 400 and body.get("error") == "expired_code", (st, body))
s_adm = login_full(PHONES["admin"])
st, body = sud(s_adm.get("access_token"), action="send_code", purpose="device")
check("DEVICE FN: never for the administrator's account", st == 400 and body.get("error") == "not_allowed", (st, body))
sql(f"insert into public.device_moves (user_id, to_device_id) select '{CUID}', 'dev-' || g from generate_series(1, 3) g")
sql("delete from private.phone_codes where phone = '96170000002'")
n_before = len(WA)
s_new2 = login_full(PHONES["citizen"])
st, body = sud(s_new2.get("access_token"), action="send_code", purpose="device")
check("DEVICE FN: after 3 moves in 30 days: 'contact the administration', no code sent",
      st == 429 and body.get("error") == "move_limit" and len(WA) == n_before, (st, body))

# tidy: the citizen's device as before
dm_clean()
d_id, d_name = (saved_dev.split("|", 1) + [""])[:2]
sql(f"update public.profiles set device_id = nullif('{d_id}', ''), device_name = nullif('{d_name}', '') where id = '{CUID}'")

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

_srv.shutdown()

# ---------------------------------------------------------------- report
passed = sum(1 for ok, *_ in results if ok)
failed = len(results) - passed
for ok, name, detail in results:
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else f"   [{detail}]"))
print(f"\n{passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
