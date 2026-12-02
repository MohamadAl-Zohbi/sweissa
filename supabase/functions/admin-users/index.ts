// =====================================================================
// Edge Function: admin-users
// Only the (single, active) administrator can call it.
//
// Actions:
//   create_for_citizen       { citizen_id, phone?, password }
//   bulk_create_for_citizens { items: [ { citizen_id, phone?, password } ] }
//   update                   { user_id, full_name, phone, email? }
//   reset_password           { user_id, password }
//   set_active               { user_id, is_active }   (freeze / unfreeze)
//
// Every app account belongs to a citizen record: accounts are only
// created FOR a citizen and linked to it (citizens.profile_id).
// Sweissa has ONE administrator: every account created here is a normal
// 'user', roles cannot be changed, and the administrator cannot be
// frozen (also enforced by the database, 11_single_admin.sql).
//
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided automatically
// by Supabase inside Edge Functions. Never put them in the app.
// =====================================================================
import { createClient } from "npm:@supabase/supabase-js@2";

const PHONE_EMAIL_DOMAIN = "app.local"; // must match the Flutter apps
const FREEZE_DURATION = "876000h"; // ~100 years
const MAX_BULK = 100; // rows per request (the app sends batches)

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

const cleanPhone = (p: unknown) => String(p ?? "").replace(/[^0-9]/g, "");
const phoneToEmail = (phone: string) => `${phone}@${PHONE_EMAIL_DOMAIN}`;
const isTaken = (msg: string) => /already|registered|exists|duplicate/i.test(msg);

type NewUser = {
  full_name?: unknown;
  phone?: unknown;
  password?: unknown;
  role?: unknown;
  email?: unknown;
};

// deno-lint-ignore no-explicit-any
type Admin = any;

// Creates the login + profile of one normal user. Returns user_id or error.
async function createOne(admin: Admin, input: NewUser) {
  const fullName = String(input.full_name ?? "").trim();
  const phone = cleanPhone(input.phone);
  const password = String(input.password ?? "");
  const email = input.email ? String(input.email).trim() : null;

  if (input.role !== undefined && input.role !== null && input.role !== "" &&
      input.role !== "user") {
    return { error: "Sweissa has one administrator. New accounts are always normal users." };
  }
  if (!fullName) return { error: "Full name is required." };
  if (phone.length < 6) return { error: "Phone number is not valid." };
  // temporary passwords: at least 8 characters, like every other password
  if (password.length < 8) return { error: "Password must be at least 8 characters." };

  // the same number written differently (03.. / 961.. / spaces) is the
  // same phone: one account per phone (23_account_phones.sql)
  const { data: taken, error: takenErr } = await admin.rpc("login_phone_taken", {
    p_phone: phone,
  });
  if (takenErr) return { error: takenErr.message };
  if (taken) return { error: "This phone number is already used." };

  // tell the database this login is created by the administrator
  // (public self-registration is refused, 11_single_admin.sql)
  const { error: allowErr } = await admin.rpc("allow_account_creation", {
    p_email: phoneToEmail(phone),
  });
  if (allowErr) return { error: allowErr.message };

  const { data: created, error } = await admin.auth.admin.createUser({
    email: phoneToEmail(phone),
    password,
    email_confirm: true,
    user_metadata: { full_name: fullName, phone },
  });
  if (error) {
    return { error: isTaken(error.message) ? "This phone number is already used." : error.message };
  }

  // the trigger already inserted a profile row; fill in the rest
  const { error: pErr } = await admin.from("profiles").upsert({
    id: created.user.id,
    full_name: fullName,
    phone,
    email,
    role: "user",
    is_active: true,
    must_change_password: true, // first login: must choose a new password
  });
  if (pErr) {
    await admin.auth.admin.deleteUser(created.user.id); // undo
    return { error: isTaken(pErr.message) ? "This phone number is already used." : pErr.message };
  }
  return { user_id: created.user.id as string, phone };
}

// Creates an app account for one citizen record and links the two.
// Phone defaults to the citizen's phone. The citizen must change the
// temporary password at the first login.
async function createForCitizen(
  admin: Admin,
  callerId: string,
  citizenIdIn: unknown,
  phoneIn: unknown,
  password: unknown,
): Promise<{ user_id: string; phone: string } | { error: string; status: number }> {
  const citizenId = String(citizenIdIn ?? "");
  if (!citizenId) return { error: "citizen_id is required.", status: 400 };

  const { data: citizen } = await admin
    .from("citizens")
    .select("id, full_name, phone, email, profile_id, archived_at")
    .eq("id", citizenId)
    .maybeSingle();
  if (!citizen) return { error: "Citizen not found.", status: 404 };
  if (citizen.archived_at) {
    return { error: "This citizen is archived. Restore the record first.", status: 400 };
  }
  if (citizen.profile_id) {
    return { error: "This citizen already has an app account.", status: 400 };
  }

  const r = await createOne(admin, {
    full_name: citizen.full_name,
    phone: phoneIn ?? citizen.phone,
    password,
    email: citizen.email,
  });
  if ("error" in r) return { error: r.error, status: 400 };

  // link only if still unlinked (two clicks at the same time)
  const { data: linked, error: lErr } = await admin
    .from("citizens")
    .update({ profile_id: r.user_id, updated_by: callerId })
    .eq("id", citizenId)
    .is("profile_id", null)
    .select("id");
  if (lErr || !linked || linked.length !== 1) {
    await admin.auth.admin.deleteUser(r.user_id); // undo
    return { error: lErr?.message ?? "This citizen already has an app account.", status: 400 };
  }
  return { user_id: r.user_id, phone: r.phone };
}

// Role of the target account (null = not found).
async function roleOf(admin: Admin, userId: string): Promise<string | null> {
  const { data } = await admin.from("profiles").select("role").eq("id", userId).maybeSingle();
  return data?.role ?? null;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return json({ ok: true });

  try {
    const admin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false, autoRefreshToken: false } },
    );

    // ---- 1) who is calling? must be the active administrator ----
    const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: auth } = await admin.auth.getUser(token);
    const caller = auth?.user;
    if (!caller) return json({ error: "You are not logged in." }, 401);

    const { data: me } = await admin
      .from("profiles")
      .select("role, is_active")
      .eq("id", caller.id)
      .maybeSingle();
    if (!me || me.role !== "admin" || me.is_active !== true) {
      return json({ error: "Only the administrator can do this." }, 403);
    }

    // ---- 2) do the action ----
    const body = await req.json();

    switch (body.action) {
      // ------------------------------------------------------------ update
      // Name, phone (= username) and email. Roles never change.
      case "update": {
        const userId = String(body.user_id ?? "");
        const fullName = String(body.full_name ?? "").trim();
        const phone = cleanPhone(body.phone);
        const email = body.email ? String(body.email).trim() : null;

        if (!userId) return json({ error: "user_id is required." }, 400);
        if (!fullName) return json({ error: "Full name is required." }, 400);
        if (phone.length < 6) return json({ error: "Phone number is not valid." }, 400);

        const { data: old } = await admin
          .from("profiles").select("phone, role").eq("id", userId).maybeSingle();
        if (!old) return json({ error: "User not found." }, 404);
        if (body.role !== undefined && body.role !== null && body.role !== old.role) {
          return json({ error: "Roles cannot be changed. Sweissa has one administrator." }, 400);
        }

        // phone is the username -> change the login too
        const phoneChanged = phone !== old.phone;
        let oldLoginEmail: string | undefined;
        if (phoneChanged) {
          const { data: taken, error: takenErr } = await admin.rpc("login_phone_taken", {
            p_phone: phone,
            p_except: userId,
          });
          if (takenErr) return json({ error: takenErr.message }, 400);
          if (taken) return json({ error: "This phone number is already used." }, 400);

          const { data: authUser } = await admin.auth.admin.getUserById(userId);
          oldLoginEmail = authUser?.user?.email ?? undefined;

          const { error } = await admin.auth.admin.updateUserById(userId, {
            email: phoneToEmail(phone),
            email_confirm: true,
          });
          if (error) {
            return json(
              { error: isTaken(error.message) ? "This phone number is already used." : error.message },
              400,
            );
          }
        }

        const { error: pErr } = await admin
          .from("profiles")
          .update({ full_name: fullName, phone, email })
          .eq("id", userId);
        if (pErr) {
          // undo the username change so login and profile stay in sync
          if (phoneChanged && oldLoginEmail) {
            const { error: undoErr } = await admin.auth.admin.updateUserById(
              userId,
              { email: oldLoginEmail, email_confirm: true },
            );
            if (undoErr) console.error("undo email change failed:", undoErr.message);
          }
          return json({ error: isTaken(pErr.message) ? "This phone number is already used." : pErr.message }, 400);
        }
        return json({ ok: true });
      }

      // ---------------------------------------------------- reset_password
      // Sets a temporary password; the user must change it at next login.
      case "reset_password": {
        const userId = String(body.user_id ?? "");
        const password = String(body.password ?? "");
        if (!userId) return json({ error: "user_id is required." }, 400);
        if (password.length < 8) {
          return json({ error: "Password must be at least 8 characters." }, 400);
        }
        if (userId === caller.id) {
          return json({ error: "Use \"Change password\" for your own account." }, 400);
        }
        if (!(await roleOf(admin, userId))) return json({ error: "User not found." }, 404);

        const { error } = await admin.auth.admin.updateUserById(userId, { password });
        if (error) return json({ error: error.message }, 400);

        const { error: pErr } = await admin.from("profiles")
          .update({ must_change_password: true })
          .eq("id", userId);
        if (pErr) return json({ error: pErr.message }, 400);

        // whoever is still logged in with the old password is logged out
        // (a reset often means the account was lost or taken over)
        const { error: sErr } = await admin.rpc("revoke_user_sessions", {
          p_user_id: userId,
        });
        if (sErr) console.error("revoke_user_sessions failed:", sErr.message);
        return json({ ok: true });
      }

      // -------------------------------------------------------- set_active
      case "set_active": {
        const userId = String(body.user_id ?? "");
        const isActive = body.is_active === true;
        if (!userId) return json({ error: "user_id is required." }, 400);

        const role = await roleOf(admin, userId);
        if (!role) return json({ error: "User not found." }, 404);
        if (role === "admin" || userId === caller.id) {
          return json({ error: "The administrator account cannot be frozen." }, 400);
        }

        // ban = the person cannot log in at all
        const { error } = await admin.auth.admin.updateUserById(userId, {
          ban_duration: isActive ? "none" : FREEZE_DURATION,
        });
        if (error) return json({ error: error.message }, 400);

        const { error: pErr } = await admin
          .from("profiles").update({ is_active: isActive }).eq("id", userId);
        if (pErr) return json({ error: pErr.message }, 400);

        // Freeze: also end the sessions of anyone already logged in.
        if (!isActive) {
          const { error: sErr } = await admin.rpc("revoke_user_sessions", {
            p_user_id: userId,
          });
          if (sErr) console.error("revoke_user_sessions failed:", sErr.message);
        }
        return json({ ok: true });
      }

      // ------------------------------------------------ create_for_citizen
      case "create_for_citizen": {
        const r = await createForCitizen(admin, caller.id, body.citizen_id, body.phone, body.password);
        if ("error" in r) return json({ error: r.error }, r.status);
        return json({ ok: true, user_id: r.user_id, phone: r.phone });
      }

      // ------------------------------------------ bulk_create_for_citizens
      // Used by "Import citizens". Each item succeeds or fails on its own.
      case "bulk_create_for_citizens": {
        const items = Array.isArray(body.items) ? body.items : [];
        if (items.length === 0) return json({ error: "Nothing to create." }, 400);
        if (items.length > MAX_BULK) {
          return json({ error: `Send at most ${MAX_BULK} accounts per request.` }, 400);
        }
        const results = [];
        for (const item of items) {
          const r = await createForCitizen(
            admin, caller.id, item?.citizen_id, item?.phone, item?.password,
          );
          results.push({
            citizen_id: String(item?.citizen_id ?? ""),
            ok: !("error" in r),
            error: "error" in r ? r.error : null,
            user_id: "user_id" in r ? r.user_id : null,
            phone: "phone" in r ? r.phone : cleanPhone(item?.phone),
          });
        }
        return json({ ok: true, results });
      }

      default:
        return json({ error: "Unknown action." }, 400);
    }
  } catch (e) {
    return json({ error: (e as Error).message ?? String(e) }, 500);
  }
});
