// =====================================================================
// signup  -  a person without an account signs up in the users app with
// a code sent to his WhatsApp (35_whatsapp_signup.sql)
//
// Public (no login; deploy with "verify JWT" OFF). Actions (POST JSON):
//   { action: "send_code", phone, purpose?: "signup" | "reset" | "device" }
//       -> sends a 6-digit code on WhatsApp (WaAPI)
//   { action: "create_account", phone, code, full_name, password }
//       -> checks the code, creates the login "<number>@app.local" with
//          his password; the account WAITS for the admin
//          (profiles.awaiting_approval). The app then logs him in.
//   { action: "reset_password", phone, code, password }
//       -> forgot password: checks the code (purpose "reset"), sets the
//          new password and logs the account out everywhere. Never for
//          the administrator's account.
//
// Move the account to a new device (36_device_move.sql). The person has
// logged in on the new device with his password (normal login), but the
// account is linked to another device. With that login's token
// (Authorization: Bearer <access token>):
//   { action: "send_code", purpose: "device" }
//       -> a code to the ACCOUNT's own WhatsApp number (no phone is typed)
//   { action: "move_device", code, device_id, device_name? }
//       -> checks the code, links this device, ends every other login of
//          the account. 3 moves in 30 days, then: contact the administration.
//
// Answers: { ok: true } or { error: "<code>", message } (status 400/401/429/502)
//   error codes: bad_phone, has_account, no_account, not_allowed, wait, too_many, not_whatsapp,
//   send_failed, bad_name, bad_password, wrong_code, expired_code,
//   too_many_tries, same_password, not_logged_in, frozen, move_limit,
//   bad_device, failed
//
// Secrets (Edge Functions > Secrets):
//   WAAPI_INSTANCE_ID, WAAPI_TOKEN   the WaAPI instance (waapi.app) linked
//                                    to the municipality's WhatsApp number
//   WAAPI_TEST_URL                   tests only: send here instead
// =====================================================================
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const answer = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
const fail = (error: string, message: string, status = 400) =>
  answer({ error, message }, status);

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

// "70 123 456" -> "96170123456" (the database's login_phone)
async function normalize(phone: unknown): Promise<string | null> {
  const { data } = await admin.rpc("login_phone", { p: String(phone ?? "") });
  return typeof data === "string" ? data : null;
}

const codeText = (code: string, purpose: string) =>
  (purpose === "reset"
    ? `السويسة: رمز تغيير كلمة المرور ${code}\n` +
      `Sweissa: your password reset code is ${code}\n`
    : purpose === "device"
    ? `السويسة: رمز تأكيد جهاز جديد ${code}\n` +
      `Sweissa: your new device code is ${code}\n`
    : `السويسة: رمز التسجيل ${code}\n` +
      `Sweissa: your sign-up code is ${code}\n`) +
  `صالح 10 دقائق - لا تعطه لأحد / valid 10 minutes - do not share it.`;

// WaAPI: POST /instances/{id}/client/action/send-message
async function sendWhatsApp(phone: string, text: string): Promise<"ok" | "not_whatsapp" | "failed"> {
  const test = Deno.env.get("WAAPI_TEST_URL");
  const id = Deno.env.get("WAAPI_INSTANCE_ID");
  const token = Deno.env.get("WAAPI_TOKEN");
  const url = test ||
    (id ? `https://waapi.app/api/v1/instances/${id}/client/action/send-message` : "");
  if (!url || (!test && !token)) return "failed";
  try {
    const res = await fetch(url, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": `Bearer ${token ?? "test"}`,
      },
      body: JSON.stringify({ chatId: `${phone}@c.us`, message: text }),
      signal: AbortSignal.timeout(15000),
    });
    const body = await res.json().catch(() => ({}));
    if (res.status === 422 && /regist|not.*whatsapp/i.test(JSON.stringify(body))) {
      return "not_whatsapp";
    }
    // the outer "status" only says the instance got it; data.status is the result
    return res.ok && body?.data?.status === "success" ? "ok" : "failed";
  } catch {
    return "failed";
  }
}

async function sendCode(phoneIn: unknown, purposeIn: unknown, ip: string | null) {
  const purpose = purposeIn === "reset" || purposeIn === "device" ? purposeIn : "signup";
  const phone = await normalize(phoneIn);
  if (!phone || phone.length < 10 || phone.length > 15) {
    return fail("bad_phone", "This phone number is not valid.");
  }
  const { data: code, error } = await admin.rpc("phone_code_issue", {
    p_phone: phone,
    p_purpose: purpose,
    p_ip: ip,
  });
  if (error) {
    const m = error.message;
    if (/already has an account/i.test(m)) return fail("has_account", m);
    if (/No account uses/i.test(m)) return fail("no_account", m);
    if (/cannot be reset here|cannot be moved here/i.test(m)) return fail("not_allowed", m);
    if (/is frozen/i.test(m)) return fail("frozen", m);
    if (/3 times in 30 days/i.test(m)) return fail("move_limit", m, 429);
    if (/Wait a minute/i.test(m)) return fail("wait", m, 429);
    if (/Too many/i.test(m)) return fail("too_many", m, 429);
    if (/not valid/i.test(m)) return fail("bad_phone", m);
    return fail("failed", "Something went wrong. Please try again.", 500);
  }
  const sent = await sendWhatsApp(phone, codeText(String(code), purpose));
  if (sent === "not_whatsapp") {
    return fail("not_whatsapp", "This number is not on WhatsApp.");
  }
  if (sent !== "ok") {
    return fail("send_failed", "The code could not be sent. Please try again in a minute.", 502);
  }
  return answer({ ok: true });
}

async function createAccount(b: Record<string, unknown>) {
  const phone = await normalize(b.phone);
  const fullName = String(b.full_name ?? "").trim().replace(/\s+/g, " ");
  const password = String(b.password ?? "");
  if (!phone || phone.length < 10 || phone.length > 15) {
    return fail("bad_phone", "This phone number is not valid.");
  }
  if (fullName.length < 3 || fullName.length > 100) {
    return fail("bad_name", "Write your full name.");
  }
  if (password.length < 8 || password.length > 72) {
    return fail("bad_password", "The password must be at least 8 characters.");
  }

  const { data: check, error: checkErr } = await admin.rpc("phone_code_check", {
    p_phone: phone,
    p_purpose: "signup",
    p_code: String(b.code ?? ""),
  });
  if (checkErr) return fail("failed", "Something went wrong. Please try again.", 500);
  if (check === "wrong") return fail("wrong_code", "The code is not correct.");
  if (check === "too_many") return fail("too_many_tries", "Too many wrong codes. Ask for a new code.");
  if (check !== "ok") return fail("expired_code", "The code has expired. Ask for a new code.");

  const { data: taken } = await admin.rpc("login_phone_taken", { p_phone: phone });
  if (taken) return fail("has_account", "This number already has an account. Log in instead.");

  const email = `${phone}@app.local`;
  // announce the login: public sign-up is refused otherwise (11_single_admin.sql)
  const { error: allowErr } = await admin.rpc("allow_account_creation", { p_email: email });
  if (allowErr) return fail("failed", "Something went wrong. Please try again.", 500);

  const { data: created, error } = await admin.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: fullName, phone },
  });
  if (error || !created?.user) {
    return /already|registered|exists/i.test(error?.message ?? "")
      ? fail("has_account", "This number already has an account. Log in instead.")
      : fail("failed", "Something went wrong. Please try again.", 500);
  }

  // waits for the admin (22_account_requests.sql); his own password
  const { error: pErr } = await admin.from("profiles").upsert({
    id: created.user.id,
    full_name: fullName,
    phone,
    role: "user",
    is_active: true,
    must_change_password: false,
    awaiting_approval: true,
  });
  if (pErr) {
    await admin.auth.admin.deleteUser(created.user.id); // undo
    return fail("failed", "Something went wrong. Please try again.", 500);
  }
  return answer({ ok: true });
}

async function resetPassword(b: Record<string, unknown>) {
  const phone = await normalize(b.phone);
  const password = String(b.password ?? "");
  if (!phone || phone.length < 10 || phone.length > 15) {
    return fail("bad_phone", "This phone number is not valid.");
  }
  if (password.length < 8 || password.length > 72) {
    return fail("bad_password", "The password must be at least 8 characters.");
  }

  const { data: check, error: checkErr } = await admin.rpc("phone_code_check", {
    p_phone: phone,
    p_purpose: "reset",
    p_code: String(b.code ?? ""),
  });
  if (checkErr) return fail("failed", "Something went wrong. Please try again.", 500);
  if (check === "wrong") return fail("wrong_code", "The code is not correct.");
  if (check === "too_many") return fail("too_many_tries", "Too many wrong codes. Ask for a new code.");
  if (check !== "ok") return fail("expired_code", "The code has expired. Ask for a new code.");

  // checked again now: never the administrator's account
  const { data: userId } = await admin.rpc("phone_reset_account", { p_phone: phone });
  if (typeof userId !== "string") {
    return fail("no_account", "No account uses this number. Create an account instead.");
  }

  const { error } = await admin.auth.admin.updateUserById(userId, { password });
  if (error) {
    return /different from the old/i.test(error.message)
      ? fail("same_password", "The new password must be different from the old one.")
      : fail("failed", "Something went wrong. Please try again.", 500);
  }
  // his own password now; every phone logged in with the old one is out
  await admin.from("profiles").update({ must_change_password: false }).eq("id", userId);
  await admin.rpc("end_all_sessions", { p_user: userId });
  return answer({ ok: true });
}

// ------------------------------------------------------------ new device
// The logged-in account of the request (the token of his normal login).
async function loggedIn(req: Request) {
  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return null;
  const { data, error } = await admin.auth.getUser(token);
  if (error || !data?.user?.phone) return null;
  let session: string | null = null;
  try {
    const claims = JSON.parse(atob(token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/")));
    session = typeof claims.session_id === "string" ? claims.session_id : null;
  } catch { /* no session id: every login ends after the move */ }
  return { id: data.user.id, phone: data.user.phone, session };
}

async function moveDevice(
  b: Record<string, unknown>,
  user: { id: string; phone: string; session: string | null },
) {
  const deviceId = String(b.device_id ?? "").trim();
  const deviceName = String(b.device_name ?? "").trim().slice(0, 120) || null;
  if (!deviceId || deviceId.length > 200) {
    return fail("bad_device", "This device could not be identified.");
  }

  const { data: check, error: checkErr } = await admin.rpc("phone_code_check", {
    p_phone: user.phone,
    p_purpose: "device",
    p_code: String(b.code ?? ""),
  });
  if (checkErr) return fail("failed", "Something went wrong. Please try again.", 500);
  if (check === "wrong") return fail("wrong_code", "The code is not correct.");
  if (check === "too_many") return fail("too_many_tries", "Too many wrong codes. Ask for a new code.");
  if (check !== "ok") return fail("expired_code", "The code has expired. Ask for a new code.");

  const { data: moved, error } = await admin.rpc("device_move", {
    p_user: user.id,
    p_device_id: deviceId,
    p_device_name: deviceName,
  });
  if (error) return fail("failed", "Something went wrong. Please try again.", 500);
  if (moved === "limit") {
    return fail(
      "move_limit",
      "This account was moved to a new device 3 times in 30 days. Please contact the administration.",
      429,
    );
  }
  if (moved === "frozen") return fail("frozen", "This account is frozen. Please contact the administration.");
  if (moved !== "ok" && moved !== "same") return fail("not_allowed", "This account cannot be moved here.");

  // the old device is out now (it cannot renew its login)
  await admin.rpc("end_other_sessions", { p_user: user.id, p_keep: user.session });
  return answer({ ok: true });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return fail("failed", "POST only.", 405);
  let b: Record<string, unknown>;
  try {
    b = await req.json();
  } catch {
    return fail("failed", "Bad request.");
  }
  const ip = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim() || null;
  switch (b.action) {
    case "send_code": {
      if (b.purpose !== "device") return await sendCode(b.phone, b.purpose, ip);
      // a device code only for the logged-in account, to its own number
      const user = await loggedIn(req);
      if (!user) return fail("not_logged_in", "Log in first.", 401);
      return await sendCode(user.phone, "device", ip);
    }
    case "move_device": {
      const user = await loggedIn(req);
      if (!user) return fail("not_logged_in", "Log in first.", 401);
      return await moveDevice(b, user);
    }
    case "create_account":
      return await createAccount(b);
    case "reset_password":
      return await resetPassword(b);
    default:
      return fail("failed", "Unknown action.");
  }
});
