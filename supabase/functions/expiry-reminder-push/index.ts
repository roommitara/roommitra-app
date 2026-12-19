// RoomMitra: "kya aapka room abhi khali hai?" push reminder (owner ko).
// Roz pg_cron -> public.run_listing_expiry() -> net.http_post -> yeh function.
// Yeh koi input nahi leti: khud DB se dekhti hai kis owner ko push bhejna baaki hai
// (reminder_sent_at set, reminder_pushed_at null), isliye verify_jwt=false rakha hai
// aur baar-baar call hone par bhi dobara push nahi jaata.
// Secret: FCM_SERVICE_ACCOUNT (push-new-room wala hi Firebase service account JSON).
import { createClient } from "npm:@supabase/supabase-js@2";

const json = (b: unknown, s = 200) =>
  new Response(JSON.stringify(b), { status: s, headers: { "Content-Type": "application/json" } });

const b64url = (d: ArrayBuffer | string) => {
  const bytes = typeof d === "string" ? new TextEncoder().encode(d) : new Uint8Array(d);
  let s = "";
  bytes.forEach((c) => (s += String.fromCharCode(c)));
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

async function accessToken(sa: { client_email: string; private_key: string }) {
  const now = Math.floor(Date.now() / 1000);
  const head = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key.replace(/-----[A-Z ]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${head}.${claim}`));
  const jwt = `${head}.${claim}.${b64url(sig)}`;
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`,
  });
  const j = await r.json();
  if (!j.access_token) throw new Error("fcm auth failed");
  return j.access_token as string;
}

Deno.serve(async () => {
  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const db = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

    // Kya kuch bhejna baaki hai?
    const nowIso = new Date().toISOString();
    const { data: pending, error: pErr } = await db.from("room_listings")
      .select("id")
      .eq("status", "approved").eq("is_available", true)
      .gt("expires_at", nowIso)
      .not("reminder_sent_at", "is", null).is("reminder_pushed_at", null)
      .limit(500);
    if (pErr) return json({ error: pErr.message }, 500);
    if (!pending || pending.length === 0) return json({ claimed: 0, sent: 0 });

    // FCM pehle: agar yeh fail ho to kuch claim nahi hota, agle din dobara koshish hogi.
    const saRaw = Deno.env.get("FCM_SERVICE_ACCOUNT");
    if (!saRaw) return json({ error: "FCM_SERVICE_ACCOUNT secret missing" }, 500);
    const sa = JSON.parse(saRaw);
    const at = await accessToken(sa);

    // Ek hi atomic UPDATE se claim, taaki do baar call hone par double push na jaye.
    const { data: claimed, error: cErr } = await db.from("room_listings")
      .update({ reminder_pushed_at: nowIso })
      .in("id", pending.map((p) => p.id))
      .is("reminder_pushed_at", null)
      .select("id, owner_id, title, expires_at");
    if (cErr) return json({ error: cErr.message }, 500);
    if (!claimed || claimed.length === 0) return json({ claimed: 0, sent: 0 });

    let sent = 0;
    const dead: string[] = [];
    for (const l of claimed) {
      const { data: tokens } = await db.from("device_tokens")
        .select("token, lang").eq("user_id", l.owner_id);
      if (!tokens || tokens.length === 0) continue;
      const days = Math.max(1, Math.ceil((new Date(l.expires_at).getTime() - Date.now()) / 86400000));
      await Promise.all(tokens.map(async (tk) => {
        const hi = tk.lang !== "en";
        const title = hi ? "क्या आपका कमरा अभी खाली है?" : "Is your room still available?";
        const body = hi
          ? `"${l.title}" की लिस्टिंग ${days} दिन में अपने-आप छिप जाएगी। अभी कन्फ़र्म करें।`
          : `"${l.title}" will auto-hide in ${days} day(s). Please confirm now.`;
        const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
          method: "POST",
          headers: { Authorization: `Bearer ${at}`, "Content-Type": "application/json" },
          body: JSON.stringify({
            message: {
              token: tk.token,
              notification: { title, body },
              data: { kind: "expiry_reminder", listing_id: String(l.id) },
              android: { priority: "HIGH", notification: { color: "#007BA7" } },
            },
          }),
        });
        if (r.ok) sent++;
        else if (r.status === 404) dead.push(tk.token); // sirf UNREGISTERED token hatao
      }));
    }
    if (dead.length) await db.from("device_tokens").delete().in("token", dead);

    return json({ claimed: claimed.length, sent });
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});
