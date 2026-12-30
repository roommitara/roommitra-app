// RoomMitra "Mitra AI" (app guide): Gemini ka surakshit darwaza. Chabi (GEMINI_API_KEY) sirf yahin rehti hai.
// Sirf login kiya hua user chala sakta hai; har user ki ghante/din ki limit hai (rate_limit_hit).
// Dhyan: verify_jwt = true sirf signature dekhta hai, public anon key bhi pass ho jati hai,
// isliye neeche userIdFrom() khud dekhta hai ki token asli login kiye hue user ka hai.
// Privacy: Gemini ko sirf user ka sawal, pichhli 6 baatein, screen ka naam aur bhasha jaati hai.
// Sirf jab user kamra hide/rented/miyad badhane/dobara list karne ki baat kare, tab uske apne kamron ka title/jagah/kiraya/haalat bhi jaati hai.
// User ki id, email ya phone kabhi nahi jaata, kamre ki id bhi model ko nahi jaati, aur sawal ka text log me save nahi hota.
// AI khud kuch nahi karta: wo sirf [[HIDE|EXTEND|RELIST:n]] sujhata hai; app confirm card dikhati hai, "Haan" dabane par hi hota hai.
import { createClient } from "npm:@supabase/supabase-js@2";
import kb from "./app_knowledge_base.json" with { type: "json" };
import {
  actionAllowed, buildSystemPrompt, cleanText, confirmText, descIntent, extractText, finalReply, MAX_MESSAGE, type OwnerRoom,
  parseAction, parseDesc, parseSearch, pickScreen, roomIntent, roomState, sanitizeHistory, searchIntent, searchText, toContents,
} from "./logic.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (b: unknown, s = 200) =>
  new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

function userIdFrom(req: Request): string | null {
  const tok = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const part = tok.split(".")[1];
  if (!part) return null;
  try {
    const b64 = part.replace(/-/g, "+").replace(/_/g, "/");
    const p = JSON.parse(atob(b64 + "=".repeat((4 - (b64.length % 4)) % 4)));
    return p?.role === "authenticated" && typeof p.sub === "string" && p.sub ? p.sub : null;
  } catch (_) {
    return null;
  }
}

// true = chalne do. Yahan paisa lagta hai, isliye limit wali table me gadbad ho to roko (fail-closed).
async function allow(uid: string, bucket: string, max: number, windowSec: number): Promise<boolean> {
  try {
    const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const { data, error } = await sb.rpc("rate_limit_hit", {
      p_user: uid, p_bucket: bucket, p_max: max, p_window_seconds: windowSec,
    });
    if (error) {
      console.error("rate_limit_hit failed", error.message);
      return false;
    }
    return data !== false;
  } catch (e) {
    console.error("rate_limit_hit error", String(e));
    return false;
  }
}

// Is user ke apne kamre (har haalat me, 10 tak). uid token se verify hua hai, body se nahi.
async function ownerRooms(uid: string): Promise<OwnerRoom[] | "unavailable"> {
  try {
    const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const { data, error } = await sb
      .from("room_listings")
      .select("id,title,locality,city,monthly_rent,status,is_available,expires_at")
      .eq("owner_id", uid)
      .order("created_at", { ascending: false })
      .limit(10);
    if (error || !Array.isArray(data)) {
      console.error("ownerRooms failed", error?.message ?? "no data");
      return "unavailable";
    }
    const now = Date.now();
    return data.map((r: Record<string, unknown>) => {
      const st = roomState(r.status, r.is_available, r.expires_at, now);
      return {
        id: String(r.id),
        title: String(r.title ?? ""),
        place: String(r.locality ?? r.city ?? ""),
        rent: Number(r.monthly_rent) || 0,
        state: st.state,
        daysLeft: st.daysLeft,
      };
    });
  } catch (e) {
    console.error("ownerRooms error", String(e).slice(0, 120));
    return "unavailable";
  }
}

const KEY = Deno.env.get("GEMINI_API_KEY") ?? "";
// Model ka naam badalna ho to Supabase secret GEMINI_MODEL me likho (comma se kai naam, pehla chalta hai, na mile to agla).
const MODELS = (Deno.env.get("GEMINI_MODEL") ?? "gemini-3.5-flash-lite,gemini-3.8-flash,gemini-3.1-flash-lite")
  .split(",").map((s) => s.trim()).filter(Boolean);

type Ask = { ok: true; text: string } | { ok: false; code: string };

// App 30 second me haar maan leta hai, isliye server 26 second ke andar sab kuch nipta deta hai.
const TOTAL_MS = 26000;
const FIRST_MODEL_MS = 9000; // pehla model dheema ho to jaldi doosre par jao

async function askGemini(system: string, contents: unknown[]): Promise<Ask> {
  const started = Date.now();
  let lastCode = "ai_failed";
  for (let mi = 0; mi < MODELS.length; mi++) {
    const model = MODELS[mi];
    // Pehle "kam sochna" (tez aur sasta) maango; model ye field na samjhe to bina uske dobara.
    for (const withThinking of [true, false]) {
      const left = TOTAL_MS - (Date.now() - started);
      if (left < 3000) return { ok: false, code: lastCode };
      const budget = mi < MODELS.length - 1 ? Math.min(FIRST_MODEL_MS, left) : left;
      let res: Response;
      try {
        res = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`, {
          method: "POST",
          headers: { "Content-Type": "application/json", "x-goog-api-key": KEY },
          body: JSON.stringify({
            systemInstruction: { parts: [{ text: system }] },
            contents,
            generationConfig: {
              temperature: 0.3,
              maxOutputTokens: 1500, // soch ke token bhi isi me ginte hain, isliye zyada rakha
              ...(withThinking ? { thinkingConfig: { thinkingLevel: "low" } } : {}),
            },
          }),
          signal: AbortSignal.timeout(budget),
        });
      } catch (e) {
        console.error("gemini fetch error", model, String(e).slice(0, 120));
        lastCode = "ai_timeout";
        break; // dheema ya net ki dikkat: agla model
      }
      const j = await res.json().catch(() => null);
      if (res.ok) {
        const { text, reason } = extractText(j);
        if (text) {
          console.log("gemini ok", model, Date.now() - started, "ms");
          return { ok: true, text };
        }
        console.error("gemini empty", model, reason);
        return { ok: false, code: reason === "MAX_TOKENS" ? "ai_too_long" : "ai_empty" };
      }
      const msg = String(j?.error?.message ?? "").slice(0, 200);
      console.error("gemini error", model, res.status, withThinking, msg);
      if (res.status === 400 && withThinking && /thinking/i.test(msg)) continue; // bina thinking ke dobara
      if (res.status === 401 || res.status === 403) return { ok: false, code: "ai_not_configured" };
      if (res.status === 404 || (res.status === 400 && /model/i.test(msg))) {
        lastCode = "ai_failed";
        break; // ye model nahi mila: agla
      }
      if (res.status === 429) {
        lastCode = "ai_busy";
        break; // is model ki limit: agla model
      }
      if (res.status >= 500) {
        lastCode = "ai_overloaded";
        break; // Google par bheed: agla model
      }
      return { ok: false, code: "ai_failed" };
    }
  }
  return { ok: false, code: lastCode };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "bad_request" }, 405);
  try {
    const uid = userIdFrom(req);
    if (!uid) return json({ error: "login required" }, 401);
    if (!KEY) return json({ error: "ai_not_configured" }, 503);

    let b: Record<string, unknown>;
    try {
      b = await req.json();
    } catch (_) {
      return json({ error: "bad_request" }, 400);
    }
    const message = cleanText(b.message, MAX_MESSAGE);
    if (!message) return json({ error: "bad_request" }, 400);

    if (!(await allow(uid, "ai_hour", 30, 3600))) return json({ error: "rate_limited" }, 429);
    if (!(await allow(uid, "ai_day", 120, 86400))) return json({ error: "rate_limited" }, 429);

    const lang = b.lang === "en" ? "en" : "hi";
    const screen = pickScreen(kb as { screens?: Record<string, unknown> }, b.screen);
    const history = sanitizeHistory(b.history);
    // Kamron ki list sirf tab load hoti hai jab hide/rented/miyad/dobara list jaisi baat ho.
    const owned = roomIntent(message, history) ? await ownerRooms(uid) : undefined;
    const wantsSearch = searchIntent(message, history);
    const wantsDesc = descIntent(message, history);
    const system = buildSystemPrompt(kb as Record<string, unknown>, screen, lang, owned, { search: wantsSearch, desc: wantsDesc });
    const contents = toContents(history, message);

    const r = await askGemini(system, contents);
    if (!r.ok) return json({ error: r.code }, r.code === "ai_busy" ? 429 : 502);

    // Jawab se [[HIDE|EXTEND|RELIST:n]] hamesha hatao. Proposal tabhi jab list model ko di gayi thi, n sahi ho aur kaam us haalat me ho sakta ho.
    const count = Array.isArray(owned) ? owned.length : 0;
    const dd = parseDesc(r.text);
    const search = wantsSearch ? parseSearch(dd.text) : null;
    const { text, index, action } = parseAction(dd.text, count);
    if (Array.isArray(owned) && index !== null && action !== null) {
      const room = owned[index - 1];
      if (!actionAllowed(room, action)) {
        return json({
          reply: lang === "hi"
            ? "यह काम इस कमरे पर अभी नहीं हो सकता। Profile > मेरी लिस्टिंग में कमरे की हालत देखें।"
            : "That cannot be done on this room right now. Please check the room's status in Profile > My listings.",
        });
      }
      return json({
        reply: confirmText(room, action, lang),
        proposal: { action: action.toLowerCase(), listing_id: room.id, title: room.title, locality: room.place, rent: room.rent },
      });
    }
    // Khoj: hamara tay kiya hua text + jaanchi hui khoj (model ka likha nahi). Description: sirf jab user ne maangi ho.
    if (search) return json({ reply: searchText(search, lang), search });
    const none = lang === "hi" ? "मैं समझ नहीं पाया, कृपया दोबारा बताइए।" : "I did not get that, please tell me again.";
    const description = wantsDesc ? dd.description : null;
    return json({ reply: finalReply(text || (description ? (lang === "hi" ? "यह रहा आपके कमरे का विवरण:" : "Here is the description for your room:") : none)), ...(description ? { description } : {}) });
  } catch (e) {
    console.error("ai-guide error", String(e).slice(0, 200));
    return json({ error: "ai_failed" }, 500);
  }
});
