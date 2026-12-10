// Smart School — Web Push sender (Supabase Edge Function, Deno)
// يقرأ اشتراكات Push المحفوظة داخل app_state.data.pushSubs ويرسل عبر web-push،
// ويحذف نقاط النهاية المنتهية (404/410). المفاتيح من أسرار Supabase فقط.
//
// الأسرار المطلوبة:
//   SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY,
//   VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY, VAPID_SUBJECT
// النشر: supabase functions deploy send-push
// توليد مفاتيح VAPID: npx web-push generate-vapid-keys

// @ts-ignore web-push ships its own types for Node; Deno resolves npm package
import webPush from "npm:web-push@3.6.7";

const VAPID_PUBLIC_KEY = Deno.env.get("VAPID_PUBLIC_KEY") || "";
const VAPID_PRIVATE_KEY = Deno.env.get("VAPID_PRIVATE_KEY") || "";
const VAPID_SUBJECT = Deno.env.get("VAPID_SUBJECT") || "mailto:creative@media.example";
const SUPABASE_URL = Deno.env.get("SUPABASE_URL") || "";
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Access-Control-Allow-Origin": "*" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, {
      headers: {
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Headers": "authorization, apikey, content-type",
        "Access-Control-Allow-Methods": "POST, OPTIONS",
      },
    });
  }
  if (!VAPID_PUBLIC_KEY || !VAPID_PRIVATE_KEY || !SUPABASE_URL || !SERVICE_KEY) {
    return json({ error: "push_not_configured", hint: "Set VAPID_* and Supabase secrets first." }, 503);
  }
  let payload: { user_ids?: string[]; title?: string; body?: string; url?: string };
  try { payload = await req.json(); } catch { return json({ error: "bad_json" }, 400); }

  const title = String(payload.title || "Smart School");
  const body = String(payload.body || "");
  const url = String(payload.url || "./index.html");
  const wanted = Array.isArray(payload.user_ids) ? payload.user_ids : null;

  // قراءة كل لقطات app_state وإخراج الاشتراكات (uid -> subscription)
  const rest = await fetch(`${SUPABASE_URL}/rest/v1/app_state?select=school_id,data`, {
    headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}` },
  });
  if (!rest.ok) return json({ error: "app_state_read_failed", status: rest.status }, 502);
  const rows: Array<{ school_id: string; data: Record<string, unknown> }> = await rest.json();

  const subs: Array<{ school_id: string; uid: string; sub: unknown }> = [];
  for (const row of rows) {
    const pushSubs = (row.data && (row.data as Record<string, unknown>).pushSubs) as
      | Record<string, { sub?: unknown }> | undefined;
    if (!pushSubs) continue;
    for (const [uid, rec] of Object.entries(pushSubs)) {
      if (wanted && !wanted.includes(uid)) continue;
      if (rec && rec.sub) subs.push({ school_id: row.school_id, uid, sub: rec.sub });
    }
  }

  webPush.setVapidDetails(VAPID_SUBJECT, VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY);
  const message = JSON.stringify({ title, body, url, tag: "smart-school", icon: "./icon-192.png" });

  let sent = 0;
  const expired: Array<{ school_id: string; uid: string }> = [];
  for (const s of subs) {
    try {
      await webPush.sendNotification(s.sub as Parameters<typeof webPush.sendNotification>[0], message);
      sent++;
    } catch (e) {
      const status = (e as { statusCode?: number })?.statusCode;
      if (status === 404 || status === 410) expired.push({ school_id: s.school_id, uid: s.uid });
      else console.warn("push send failed", s.uid, status, e);
    }
  }

  // حذف المنتهي من لقطة app_state (قراءة-تعديل-كتابة لكل مدرسة متأثرة)
  const touched = new Set(expired.map((x) => x.school_id));
  for (const schoolId of touched) {
    const row = rows.find((r) => r.school_id === schoolId);
    if (!row || !row.data) continue;
    const data = JSON.parse(JSON.stringify(row.data)) as Record<string, unknown>;
    const pushSubs = data.pushSubs as Record<string, unknown> | undefined;
    if (!pushSubs) continue;
    for (const x of expired.filter((e) => e.school_id === schoolId)) delete pushSubs[x.uid];
    await fetch(`${SUPABASE_URL}/rest/v1/app_state?school_id=eq.${schoolId}`, {
      method: "PATCH",
      headers: {
        apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`,
        "Content-Type": "application/json", Prefer: "return=minimal",
      },
      body: JSON.stringify({ data }),
    });
  }

  return json({ sent, pruned: expired.length, total: subs.length });
});
