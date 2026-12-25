// RoomMitra: user apna account khud hamesha ke liye hata sakta hai (Play Store ka rule).
// Kya hota hai:
//   1) Login token se pata chalta hai ki kaun hai. Sirf wahi apna khata hata sakta hai.
//   2) Admin khata yahan se nahi hatta (galti se admin lock na ho jaye).
//   3) Storage bucket "room-photos" ke <uid>/ folder ki saari files (sab sub-folder samet) hat jaati hain.
//   4) Auth user delete hota hai. Database ki baaki saari rows ON DELETE CASCADE se apne aap hat jaati hain
//      (profile, listings, private phone/address, favourites, alerts, notifications, device tokens, views).
//      Sirf room_reports ki rows rehti hain, reporter khali (NULL) ho jaata hai.
// Body: {"confirm": true}. Naam, email ya photo ki koi jankari logs mein nahi likhi jaati.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (b: unknown, s = 200) =>
  new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

const BUCKET = "room-photos";
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// deno-lint-ignore no-explicit-any
type Storage = any;

// <uid>/ ke andar ki har file ka poora path (folders me ghus kar)
async function listAllFiles(storage: Storage, root: string): Promise<string[]> {
  const files: string[] = [];
  const dirs: string[] = [root];
  while (dirs.length > 0) {
    const dir = dirs.pop()!;
    let offset = 0;
    while (true) {
      const { data, error } = await storage.list(dir, { limit: 100, offset });
      if (error) throw new Error(`list failed: ${error.message}`);
      if (!data || data.length === 0) break;
      // deno-lint-ignore no-explicit-any
      for (const o of data as any[]) {
        const path = `${dir}/${o.name}`;
        if (o.id === null || o.id === undefined) dirs.push(path); // folder
        else files.push(path);
      }
      if (data.length < 100) break;
      offset += data.length;
    }
  }
  return files;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const admin = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    // 1) kaun hai? (token se; body ya header ka koi user-id nahi maana jaata)
    const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    if (!jwt) return json({ error: "not_signed_in" }, 401);
    const { data: u, error: uErr } = await admin.auth.getUser(jwt);
    const user = u?.user;
    if (uErr || !user || !UUID_RE.test(user.id)) return json({ error: "not_signed_in" }, 401);

    // 2) saaf haan chahiye
    let body: { confirm?: unknown } = {};
    try {
      body = await req.json();
    } catch (_) { /* khali body */ }
    if (body.confirm !== true) return json({ error: "confirm_required" }, 400);

    // 3) admin khata nahi hatega
    const { data: adm, error: aErr } = await admin
      .from("admins").select("user_id").eq("user_id", user.id).maybeSingle();
    if (aErr) throw new Error(`admin check failed: ${aErr.message}`);
    if (adm) return json({ error: "admin_account" }, 403);

    // 4) photos hatao (pehle yeh, taaki fail ho to khata bacha rahe aur dobara try ho sake)
    const storage = admin.storage.from(BUCKET);
    const files = await listAllFiles(storage, user.id);
    for (let i = 0; i < files.length; i += 100) {
      const { error } = await storage.remove(files.slice(i, i + 100));
      if (error) throw new Error(`storage remove failed: ${error.message}`);
    }

    // 5) khata hatao (database cascade)
    const { error: dErr } = await admin.auth.admin.deleteUser(user.id);
    if (dErr) throw new Error(`delete user failed: ${dErr.message}`);

    console.log(`account deleted, files removed: ${files.length}`);
    return json({ ok: true, files_removed: files.length });
  } catch (e) {
    console.error("delete-my-account failed:", (e as Error).message);
    return json({ error: "failed" }, 500);
  }
});
