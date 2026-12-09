// =====================================================================
// Edge Function: send-push
// Called ONLY by the database (33_push.sql, pg_net) after notifications
// are added: { ids: [notification ids] }. It writes each notification as a
// short text in the language of the device (ar / en) and sends it to the
// citizen's devices with Firebase Cloud Messaging (HTTP v1).
//
// Secrets (Supabase > Edge Functions > Secrets):
//   PUSH_WEBHOOK_SECRET       the same secret as in set_push_config(...)
//   FIREBASE_SERVICE_ACCOUNT  the Firebase service-account JSON (one line)
//   APP_URL                   the users app address, e.g. https://app.sweissa.com
//   FCM_TEST_URL              LOCAL TESTS ONLY: send to this address
//                             instead of Firebase (no Google login)
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided by Supabase.
//
// Deployed WITHOUT the JWT check (the database has no user token); the
// x-push-secret header is checked instead.
// =====================================================================
import { createClient } from "npm:@supabase/supabase-js@2";

type Row = Record<string, unknown>;
type Lang = "ar" | "en";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

// ------------------------------------------------------------ texts
// Kept the same as the app (users/lib/l10n, notifications_page.dart).
const s = (v: unknown) => (v === null || v === undefined ? "" : String(v)).trim();

function money(amount: unknown, currency: unknown): string {
  const n = Number(amount ?? 0);
  const whole = Number.isInteger(n);
  const [i, d] = (whole ? String(Math.round(n)) : n.toFixed(2)).split(".");
  const digits = i.replace(/\B(?=(\d{3})+(?!\d))/g, ",");
  return `${digits}${d ? "." + d : ""} ${s(currency) || "USD"}`;
}

const T = {
  en: {
    pending: "Received", in_progress: "In progress", resolved: "Resolved", rejected: "Rejected",
    report: (t: string, st: string) => `Your report "${t}" is now: ${st}`,
    newBill: (n: string) => `New bill ${n}`,
    payment: (a: string) => `Payment received: ${a}`,
    receipt: (n: string) => `Receipt ${n}`,
    newFee: (f: string, a: string) => `New fee: ${f} – ${a}`,
    approved: "Your account is approved. You are now a verified citizen.",
    needsInfo: "The municipality needs more information for your account.",
    refused: "Your account request was refused.",
    reqUpdated: "Your account request was updated.",
    billCancelled: (n: string) => `Bill ${n} was cancelled`,
    payCancelled: (a: string) => `Payment of ${a} was cancelled`,
    exempted: (f: string) => `You are exempted from: ${f}`,
    reason: (r: string) => `Reason: ${r}`,
    apptConfirmed: (x: string) => `Your appointment is confirmed: ${x}`,
    apptMoved: (x: string) => `Your appointment was moved: ${x}`,
    apptCancelled: (x: string) => `Your appointment was cancelled: ${x}`,
    apptCompleted: (x: string) => `Your appointment is done: ${x}`,
    apptNew: (x: string) => `New appointment: ${x}`,
    paper: {
      pending: (x: string) => `Your request for ${x} is waiting again`,
      processing: (x: string) => `Your request for ${x} is being prepared`,
      approved: (x: string) => `${x} is ready: collect it at the office`,
      rejected: (x: string) => `Your request for ${x} was rejected`,
      completed: (x: string) => `${x}: collected`,
    } as Record<string, (x: string) => string>,
    proofRejected: (n: string) => `Your receipt for bill ${n} was not accepted`,
    due: (what: string, days: number) =>
      days <= 0 ? `${what} is due today` : days === 1 ? `${what} is due tomorrow` : `${what} is due in ${days} days`,
    bill: (n: string) => `Bill ${n}`,
    overdue: (what: string) => `${what} is overdue`,
    dueBody: (a: string, d: string) => `Left to pay: ${a} · Due date: ${d}`,
    overdueBody: (a: string, d: string) => `Left to pay: ${a} · It was due on ${d}`,
    household: "Fee of your household",
    app: "Sweissa",
  },
  ar: {
    pending: "تم الاستلام", in_progress: "قيد المعالجة", resolved: "تمّت المعالجة", rejected: "مرفوض",
    report: (t: string, st: string) => `بلاغك "${t}" أصبح: ${st}`,
    newBill: (n: string) => `فاتورة جديدة ${n}`,
    payment: (a: string) => `تم استلام دفعة: ${a}`,
    receipt: (n: string) => `إيصال ${n}`,
    newFee: (f: string, a: string) => `رسم جديد: ${f} – ${a}`,
    approved: "تمّت الموافقة على حسابك. أنت الآن مواطن موثَّق.",
    needsInfo: "تحتاج البلدية إلى معلومات إضافية لحسابك.",
    refused: "تمّ رفض طلب حسابك.",
    reqUpdated: "تمّ تحديث طلب حسابك.",
    billCancelled: (n: string) => `تمّ إلغاء الفاتورة ${n}`,
    payCancelled: (a: string) => `تمّ إلغاء دفعة بقيمة ${a}`,
    exempted: (f: string) => `تمّ إعفاؤك من: ${f}`,
    reason: (r: string) => `السبب: ${r}`,
    apptConfirmed: (x: string) => `تم تأكيد موعدك: ${x}`,
    apptMoved: (x: string) => `تم تغيير موعدك: ${x}`,
    apptCancelled: (x: string) => `تم إلغاء موعدك: ${x}`,
    apptCompleted: (x: string) => `تمّ موعدك: ${x}`,
    apptNew: (x: string) => `موعد جديد: ${x}`,
    paper: {
      pending: (x: string) => `طلبك لـ${x} بالانتظار مجدداً`,
      processing: (x: string) => `طلبك لـ${x} قيد التحضير`,
      approved: (x: string) => `${x} جاهزة: استلمها من المكتب`,
      rejected: (x: string) => `تم رفض طلبك لـ${x}`,
      completed: (x: string) => `${x}: تم الاستلام`,
    } as Record<string, (x: string) => string>,
    proofRejected: (n: string) => `لم يُقبل إيصالك للفاتورة ${n}`,
    due: (what: string, days: number) =>
      days <= 0 ? `يستحق ${what} اليوم` : days === 1 ? `يستحق ${what} غداً`
        : days === 2 ? `يستحق ${what} بعد يومين` : `يستحق ${what} بعد ${days} أيام`,
    bill: (n: string) => `الفاتورة ${n}`,
    overdue: (what: string) => `تأخر دفع ${what}`,
    dueBody: (a: string, d: string) => `المتبقي للدفع: ${a} · تاريخ الاستحقاق: ${d}`,
    overdueBody: (a: string, d: string) => `المتبقي للدفع: ${a} · كان تاريخ الاستحقاق ${d}`,
    household: "رسم على أسرتك",
    app: "السويسة",
  },
};

/** The title and text of one notification, like the app shows it. */
export function textOf(kind: string, d: Row, lang: Lang): { title: string; body: string } {
  const t = T[lang];
  const reason = s(d.reason) ? t.reason(s(d.reason)) : "";
  switch (kind) {
    case "report_status": {
      const st = (t as Record<string, unknown>)[s(d.status)];
      return { title: t.report(s(d.title), typeof st === "string" ? st : s(d.status)), body: s(d.answer) };
    }
    case "new_bill":
      return { title: t.newBill(s(d.invoice_number)), body: s(d.description) };
    case "payment":
      return { title: t.payment(money(d.amount, d.currency)), body: t.receipt(s(d.receipt_number)) };
    case "new_fee":
      return { title: t.newFee(s(d.fee_name), money(d.amount, d.currency)), body: "" };
    case "request_status":
      return {
        title: ({ approved: t.approved, needs_info: t.needsInfo, refused: t.refused } as Record<string, string>)[s(d.status)] ??
          t.reqUpdated,
        body: s(d.note),
      };
    case "bill_cancelled":
      return { title: t.billCancelled(s(d.invoice_number)), body: reason };
    case "payment_cancelled":
      return {
        title: t.payCancelled(money(d.amount, d.currency)),
        body: [t.receipt(s(d.receipt_number)), reason].filter(Boolean).join(" · "),
      };
    case "fee_exempted":
      return { title: t.exempted(s(d.fee_name)), body: reason };
    case "appointment": {
      const x = s(d.subject);
      const title = d.moved === true ? t.apptMoved(x) : ({
        confirmed: t.apptConfirmed(x), cancelled: t.apptCancelled(x), completed: t.apptCompleted(x),
      } as Record<string, string>)[s(d.status)] ?? t.apptNew(x);
      const when = `${s(d.date)} ${s(d.time)}`.trim();
      const note = s(d.status) === "cancelled" && s(d.note) ? t.reason(s(d.note)) : "";
      return { title, body: [when, note].filter(Boolean).join(" · ") };
    }
    case "proof_rejected":
      return { title: t.proofRejected(s(d.invoice_number)), body: reason };
    case "bill_due_soon":
    case "bill_overdue":
    case "fee_due_soon":
    case "fee_overdue": {
      const isFee = kind.startsWith("fee_");
      const what = isFee
        ? `${s(d.fee_name)} ${d.month ? `${d.month}/` : ""}${s(d.year)}`.trim()
        : t.bill(s(d.invoice_number));
      const late = kind.endsWith("overdue");
      const a = money(d.amount, d.currency);
      const body = late ? t.overdueBody(a, s(d.due_date)) : t.dueBody(a, s(d.due_date));
      return {
        title: late ? t.overdue(what) : t.due(what, Number(d.days ?? 0)),
        body: isFee && d.household === true ? `${body} · ${t.household}` : body,
      };
    }
    case "service_request": {
      const f = t.paper[s(d.status)] ?? t.paper.pending;
      const note = s(d.note);
      return {
        title: f(s(d.title)),
        body: note ? (s(d.status) === "rejected" ? t.reason(note) : note) : s(d.number),
      };
    }
    case "announcement":
      return { title: s(d.title), body: s(d.body) };
    default:
      return { title: t.app, body: "" };
  }
}

// ------------------------------------------------------------ Google login
let cached: { token: string; until: number } | null = null;

function b64url(data: ArrayBuffer | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : new Uint8Array(data);
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function googleToken(sa: Row): Promise<string> {
  if (cached && cached.until > Date.now() + 60_000) return cached.token;
  const now = Math.floor(Date.now() / 1000);
  const head = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = s(sa.private_key).replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${head}.${claims}`));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${head}.${claims}.${b64url(sig)}`,
    }),
  });
  const body = await res.json();
  if (!res.ok || !body.access_token) throw new Error(`Google login failed: ${res.status}`);
  cached = { token: body.access_token, until: Date.now() + Number(body.expires_in ?? 3600) * 1000 };
  return cached.token;
}

// ------------------------------------------------------------ main
Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "POST only" }, 405);
  const secret = Deno.env.get("PUSH_WEBHOOK_SECRET") ?? "";
  if (!secret || req.headers.get("x-push-secret") !== secret) {
    return json({ error: "Not allowed" }, 401);
  }

  let ids: number[] = [];
  try {
    const body = await req.json();
    ids = (Array.isArray(body?.ids) ? body.ids : []).map(Number).filter(Number.isFinite).slice(0, 500);
  } catch (_) {
    return json({ error: "Bad request" }, 400);
  }
  if (!ids.length) return json({ sent: 0 });

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
  const { data: notes, error } = await db.from("notifications").select("id, profile_id, kind, data").in("id", ids);
  if (error) return json({ error: error.message }, 500);
  const profiles = [...new Set((notes ?? []).map((n: Row) => n.profile_id))];
  const { data: devices } = profiles.length
    ? await db.from("push_devices").select("token, profile_id, lang, platform").in("profile_id", profiles)
    : { data: [] };

  const testUrl = Deno.env.get("FCM_TEST_URL");
  let url = testUrl ?? "";
  let auth = "Bearer test";
  if (!testUrl) {
    const raw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
    if (!raw) return json({ error: "Firebase is not set up" }, 503);
    const sa = JSON.parse(raw);
    url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;
    auth = `Bearer ${await googleToken(sa)}`;
  }
  const appUrl = (Deno.env.get("APP_URL") ?? "").replace(/\/+$/, "");

  const jobs: { token: string; message: Row }[] = [];
  for (const n of (notes ?? []) as Row[]) {
    for (const d of ((devices ?? []) as Row[]).filter((x) => x.profile_id === n.profile_id)) {
      const lang: Lang = d.lang === "en" ? "en" : "ar";
      const { title, body } = textOf(s(n.kind), (n.data ?? {}) as Row, lang);
      const cut = (x: string, max: number) => (x.length > max ? x.slice(0, max - 1) + "…" : x);
      jobs.push({
        token: s(d.token),
        message: {
          token: d.token,
          notification: { title: cut(title || T[lang].app, 150), body: cut(body, 400) },
          data: { kind: s(n.kind), notification_id: String(n.id) },
          android: { priority: "high" },
          webpush: {
            headers: { Urgency: "high" },
            notification: {
              dir: lang === "ar" ? "rtl" : "ltr",
              lang,
              ...(appUrl ? { icon: `${appUrl}/icons/Icon-192.png` } : {}),
            },
            ...(appUrl ? { fcm_options: { link: `${appUrl}/` } } : {}),
          },
        },
      });
    }
  }

  let sent = 0;
  const dead: string[] = [];
  for (let i = 0; i < jobs.length; i += 20) {
    await Promise.all(jobs.slice(i, i + 20).map(async (j) => {
      try {
        const res = await fetch(url, {
          method: "POST",
          headers: { "Content-Type": "application/json", Authorization: auth },
          body: JSON.stringify({ message: j.message }),
        });
        if (res.ok) {
          sent++;
        } else {
          const text = await res.text();
          // the device uninstalled the app / turned notifications off
          if (res.status === 404 || /UNREGISTERED|registration-token-not-registered|not a valid FCM registration token/i.test(text)) {
            dead.push(j.token);
          }
        }
      } catch (_) {
        // network problem: this message is lost, the notification stays in the app
      }
    }));
  }
  if (dead.length) await db.from("push_devices").delete().in("token", dead);
  return json({ sent, removed: dead.length, devices: jobs.length });
});
