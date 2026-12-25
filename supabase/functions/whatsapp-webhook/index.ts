import { createClient } from "npm:@supabase/supabase-js@2";

const VERIFY_TOKEN = Deno.env.get("WHATSAPP_VERIFY_TOKEN") ?? "";
const APP_SECRET = Deno.env.get("WHATSAPP_APP_SECRET") ?? "";
const ACCESS_TOKEN = Deno.env.get("WHATSAPP_ACCESS_TOKEN") ?? "";
const GRAPH_VERSION = Deno.env.get("WHATSAPP_GRAPH_VERSION") ?? "v23.0";
const PHONE_NUMBER_ID = Deno.env.get("WHATSAPP_PHONE_NUMBER_ID") ?? "";
const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const BUCKET = "alnum-media";

const db = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}

async function validSignature(raw: string, header: string | null) {
  if (!APP_SECRET || !header?.startsWith("sha256=")) return false;
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(APP_SECRET),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(raw),
  ));
  const hex = [...signature].map((b) => b.toString(16).padStart(2, "0")).join("");
  const supplied = header.slice(7).toLowerCase();
  if (hex.length !== supplied.length) return false;
  let diff = 0;
  for (let i = 0; i < hex.length; i++) diff |= hex.charCodeAt(i) ^ supplied.charCodeAt(i);
  return diff === 0;
}

async function saveMedia(mediaId: string, messageId: string, kind: string, mime: string, filename?: string) {
  if (!ACCESS_TOKEN) throw new Error("WHATSAPP_ACCESS_TOKEN belum diatur");
  const metaRes = await fetch(`https://graph.facebook.com/${GRAPH_VERSION}/${mediaId}`, {
    headers: { Authorization: `Bearer ${ACCESS_TOKEN}` },
  });
  if (!metaRes.ok) throw new Error(`Gagal mengambil metadata media: ${metaRes.status}`);
  const meta = await metaRes.json();
  if (!meta.url) throw new Error("URL media WhatsApp tidak tersedia");
  const maxBytes = 20 * 1024 * 1024;
  if (Number(meta.file_size || 0) > maxBytes) throw new Error("Ukuran media melebihi batas penyimpanan ALNUM (20 MB)");
  const fileRes = await fetch(meta.url, { headers: { Authorization: `Bearer ${ACCESS_TOKEN}` } });
  if (!fileRes.ok) throw new Error(`Gagal mengunduh media WhatsApp: ${fileRes.status}`);
  const declaredLength = Number(fileRes.headers.get("content-length") || 0);
  if (declaredLength > maxBytes) throw new Error("Ukuran media melebihi batas penyimpanan ALNUM (20 MB)");
  const bytes = new Uint8Array(await fileRes.arrayBuffer());
  if (bytes.byteLength > maxBytes) throw new Error("Ukuran media melebihi batas penyimpanan ALNUM (20 MB)");
  const ext = (filename?.split(".").pop() || mime.split("/").pop() || kind).replace(/[^a-zA-Z0-9]/g, "").slice(0, 8) || "bin";
  const path = `whatsapp/${new Date().toISOString().slice(0, 10)}/${messageId}-${mediaId}.${ext}`;
  const { error } = await db.storage.from(BUCKET).upload(path, bytes, {
    contentType: mime || meta.mime_type || "application/octet-stream",
    upsert: true,
  });
  if (error) throw error;
  return { bucket: BUCKET, path, mime_type: mime || meta.mime_type || "", filename: filename || "", media_type: kind };
}

function extractMedia(message: any) {
  const kind = message.type;
  const item = message[kind];
  if (!item?.id) return null;
  return { id: String(item.id), type: String(kind), mime: String(item.mime_type || ""), filename: item.filename ? String(item.filename) : undefined, caption: item.caption ? String(item.caption) : "" };
}

Deno.serve(async (req) => {
  if (req.method === "GET") {
    const url = new URL(req.url);
    const mode = url.searchParams.get("hub.mode");
    const token = url.searchParams.get("hub.verify_token");
    const challenge = url.searchParams.get("hub.challenge");
    if (mode === "subscribe" && token && token === VERIFY_TOKEN && challenge) {
      return new Response(challenge, { status: 200, headers: { "content-type": "text/plain" } });
    }
    return new Response("Verification failed", { status: 403 });
  }

  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!SUPABASE_URL || !SERVICE_ROLE_KEY || !PHONE_NUMBER_ID) {
    return json({ error: "Konfigurasi Supabase/WhatsApp belum lengkap" }, 500);
  }

  const raw = await req.text();
  if (!(await validSignature(raw, req.headers.get("x-hub-signature-256")))) {
    return json({ error: "Invalid webhook signature" }, 401);
  }

  let payload: any;
  try { payload = JSON.parse(raw); } catch { return json({ error: "Invalid JSON" }, 400); }

  try {
    for (const entry of payload.entry ?? []) {
      for (const change of entry.changes ?? []) {
        if (change.field !== "messages") continue;
        const value = change.value ?? {};
        const contacts = new Map((value.contacts ?? []).map((c: any) => [String(c.wa_id), c]));
        for (const msg of value.messages ?? []) {
          const sender = String(msg.from ?? "");
          const contact: any = contacts.get(sender);
          const media = extractMedia(msg);
          let storedMedia: any = null;
          let mediaError = "";
          if (media) {
            try {
              storedMedia = await saveMedia(media.id, String(msg.id), media.type, media.mime, media.filename);
            } catch (e) {
              mediaError = e instanceof Error ? e.message : "Media gagal disimpan";
            }
          }
          const textBody = msg.text?.body || media?.caption || (media ? `[${media.type} WhatsApp]` : `[${msg.type || "Pesan"}]`);
          const { error } = await db.from("alnum_whatsapp_messages").upsert({
            whatsapp_message_id: String(msg.id),
            sender_phone: sender,
            sender_name: contact?.profile?.name || "",
            message_text: String(textBody).slice(0, 10000),
            message_time: new Date(Number(msg.timestamp || Date.now() / 1000) * 1000).toISOString(),
            device_name: "WhatsApp Business",
            source: "WhatsApp Cloud API",
            media: storedMedia,
            media_error: mediaError || null,
            raw_message_type: String(msg.type || "unknown"),
          }, { onConflict: "whatsapp_message_id" });
          if (error) throw error;
        }
      }
    }
    return json({ received: true });
  } catch (error) {
    console.error("ALNUM WhatsApp webhook error:", error);
    return json({ error: "Webhook processing failed" }, 500);
  }
});
