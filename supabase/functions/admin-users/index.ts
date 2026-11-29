// =====================================================================
// Edge Function: admin-users
// Only an active admin can call it. Actions:
//   create         { full_name, phone, password, role, email? }
//   bulk_create    { rows: [ { full_name, phone, password, role, email? } ] }
//   update         { user_id, full_name, phone, role, email? }
//   reset_password { user_id, password }
//   set_active     { user_id, is_active }   (freeze / unfreeze)
//
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided automatically
// by Supabase inside Edge Functions. Never put them in the app.
// =====================================================================
import { createClient } from "npm:@supabase/supabase-js@2";

const PHONE_EMAIL_DOMAIN = "app.local"; // must match the Flutter app
const ROLES = ["admin", "user"];
const FREEZE_DURATION = "876000h"; // ~100 years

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

type NewUser = {
  full_name?: unknown;
  phone?: unknown;
  password?: unknown;
  role?: unknown;
  email?: unknown;
};

// Creates the login + profile for one person. Returns user_id or an error.
// deno-lint-ignore no-explicit-any
async function createOne(admin: any, input: NewUser) {
  const fullName = String(input.full_name ?? "").trim();
  const phone = cleanPhone(input.phone);
  const password = String(input.password ?? "");
  const role = ROLES.includes(String(input.role)) ? String(input.role) : "user";
  const email = input.email ? String(input.email).trim() : null;

  if (!fullName) return { error: "Full name is required." };
  if (phone.length < 6) return { error: "Phone number is not valid." };
  if (password.length < 6) return { error: "Password must be at least 6 characters." };

  const { data: created, error } = await admin.auth.admin.createUser({
    email: phoneToEmail(phone),
    password,
    email_confirm: true,
    user_metadata: { full_name: fullName, phone },
  });
  if (error) {
    const taken = /already|registered|exists/i.test(error.message);
    return { error: taken ? "This phone number is already used." : error.message };
  }

  // the trigger already inserted a profile row; fill in the rest
  const { error: pErr } = await admin.from("profiles").upsert({
    id: created.user.id,
    full_name: fullName,
    phone,
    email,
    role,
    is_active: true,
    must_change_password: true,
  });
  if (pErr) {
    await admin.auth.admin.deleteUser(created.user.id); // undo
    return { error: pErr.message };
  }
  return { user_id: created.user.id as string };
}

const MAX_BULK = 100; // rows per request (the app sends batches)

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return json({ ok: true });

  try {
    const admin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false, autoRefreshToken: false } },
    );

    // ---- 1) who is calling? must be an active admin ----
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
      return json({ error: "Only admins can do this." }, 403);
    }

    // ---- 2) do the action ----
    const body = await req.json();

    switch (body.action) {
      // ------------------------------------------------------------ create
      case "create": {
        const r = await createOne(admin, body);
        if ("error" in r) return json({ error: r.error }, 400);
        return json({ ok: true, user_id: r.user_id });
      }

      // ------------------------------------------------------- bulk_create
      // { rows: [{ full_name, phone, password, role, email? }, ...] }
      // Each row succeeds or fails on its own.
      case "bulk_create": {
        const rows = Array.isArray(body.rows) ? body.rows : [];
        if (rows.length === 0) return json({ error: "No rows to import." }, 400);
        if (rows.length > MAX_BULK) {
          return json({ error: `Send at most ${MAX_BULK} rows per request.` }, 400);
        }

        const results = [];
        for (const row of rows) {
          const r = await createOne(admin, row);
          results.push({
            phone: cleanPhone(row.phone),
            ok: !("error" in r),
            error: "error" in r ? r.error : null,
            user_id: "user_id" in r ? r.user_id : null,
          });
        }
        return json({ ok: true, results });
      }

      // ------------------------------------------------------------ update
      case "update": {
        const userId = String(body.user_id ?? "");
        const fullName = String(body.full_name ?? "").trim();
        const phone = cleanPhone(body.phone);
        const role = ROLES.includes(body.role) ? body.role : "user";
        const email = body.email ? String(body.email).trim() : null;

        if (!userId) return json({ error: "user_id is required." }, 400);
        if (!fullName) return json({ error: "Full name is required." }, 400);
        if (phone.length < 6) return json({ error: "Phone number is not valid." }, 400);

        const { data: old } = await admin
          .from("profiles").select("phone, role").eq("id", userId).maybeSingle();
        if (!old) return json({ error: "User not found." }, 404);

        if (userId === caller.id && role !== old.role) {
          return json({ error: "You cannot change your own role." }, 400);
        }

        // phone is the username -> change the login too
        if (phone !== old.phone) {
          const { error } = await admin.auth.admin.updateUserById(userId, {
            email: phoneToEmail(phone),
            email_confirm: true,
          });
          if (error) {
            const taken = /already|registered|exists/i.test(error.message);
            return json(
              { error: taken ? "This phone number is already used." : error.message },
              400,
            );
          }
        }

        const { error: pErr } = await admin
          .from("profiles")
          .update({ full_name: fullName, phone, role, email })
          .eq("id", userId);
        if (pErr) return json({ error: pErr.message }, 400);
        return json({ ok: true });
      }

      // ---------------------------------------------------- reset_password
      case "reset_password": {
        const userId = String(body.user_id ?? "");
        const password = String(body.password ?? "");
        if (!userId) return json({ error: "user_id is required." }, 400);
        if (password.length < 6) {
          return json({ error: "Password must be at least 6 characters." }, 400);
        }

        const { error } = await admin.auth.admin.updateUserById(userId, { password });
        if (error) return json({ error: error.message }, 400);

        await admin.from("profiles")
          .update({ must_change_password: userId !== caller.id })
          .eq("id", userId);
        return json({ ok: true });
      }

      // -------------------------------------------------------- set_active
      case "set_active": {
        const userId = String(body.user_id ?? "");
        const isActive = body.is_active === true;
        if (!userId) return json({ error: "user_id is required." }, 400);
        if (userId === caller.id) {
          return json({ error: "You cannot freeze your own account." }, 400);
        }

        // ban = the person cannot log in at all
        const { error } = await admin.auth.admin.updateUserById(userId, {
          ban_duration: isActive ? "none" : FREEZE_DURATION,
        });
        if (error) return json({ error: error.message }, 400);

        const { error: pErr } = await admin
          .from("profiles").update({ is_active: isActive }).eq("id", userId);
        if (pErr) return json({ error: pErr.message }, 400);

        // Freeze: also end the sessions of anyone already logged in,
        // so their login cannot be renewed (06_freeze_sessions.sql).
        if (!isActive) {
          const { error: sErr } = await admin.rpc("revoke_user_sessions", {
            p_user_id: userId,
          });
          if (sErr) console.error("revoke_user_sessions failed:", sErr.message);
        }
        return json({ ok: true });
      }

      default:
        return json({ error: "Unknown action." }, 400);
    }
  } catch (e) {
    return json({ error: (e as Error).message ?? String(e) }, 500);
  }
});
