// auth.ts — كلمات المرور (PBKDF2-SHA256 مطابقة لـ database.py ونسخة الويب) والجلسات
// مبنية على Web Crypto فتعمل في Deno (Supabase Edge) دون مكتبات.
import { env } from "./db.ts";

const ITERATIONS = 310_000;
const enc = new TextEncoder();

const toHex = (b: Uint8Array) => Array.from(b, (x) => x.toString(16).padStart(2, "0")).join("");
function fromHex(h: string): Uint8Array {
  if (!/^[0-9a-f]*$/i.test(h) || h.length % 2) throw new Error("hex");
  const out = new Uint8Array(h.length / 2);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(h.slice(i * 2, i * 2 + 2), 16);
  return out;
}
function safeEqual(a: Uint8Array, b: Uint8Array) {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a[i] ^ b[i];
  return d === 0;
}

async function pbkdf2(password: string, salt: Uint8Array, iterations: number, len: number) {
  const key = await crypto.subtle.importKey("raw", enc.encode(password), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits({ name: "PBKDF2", hash: "SHA-256", salt, iterations }, key, len * 8);
  return new Uint8Array(bits);
}

async function sha256Hex(s: string) {
  return toHex(new Uint8Array(await crypto.subtle.digest("SHA-256", enc.encode(s))));
}

export async function hashPassword(password: string): Promise<string> {
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const digest = await pbkdf2(password, salt, ITERATIONS, 32);
  return `pbkdf2_sha256$${ITERATIONS}$${toHex(salt)}$${toHex(digest)}`;
}

/** يعيد [صحيحة؟, بصيغة قديمة SHA256؟] تماماً مثل _verify_password */
export async function verifyPassword(password: string, stored: string | null): Promise<[boolean, boolean]> {
  if (!stored) return [false, false];
  if (stored.startsWith("pbkdf2_sha256$")) {
    try {
      const [, it, saltHex, digestHex] = stored.split("$");
      const expected = fromHex(digestHex);
      if (!expected.length) return [false, false];
      const actual = await pbkdf2(password, fromHex(saltHex), Number(it), expected.length);
      return [safeEqual(actual, expected), false];
    } catch {
      return [false, false];
    }
  }
  const legacy = await sha256Hex(password);
  return [safeEqual(enc.encode(legacy), enc.encode(stored)), true];
}

// ── الجلسة: رمز موقّع HMAC يحفظه التطبيق ويرسله مع كل طلب ──
export type SessionUser = { id: number; username: string; name: string; role: string };

const SESSION_HOURS = Number(env("SESSION_HOURS") || 24 * 30);

function secret(): string {
  const s = env("SESSION_SECRET");
  if (s && s.length >= 16) return s;
  // بديل احتياطي مشتق من رابط القاعدة (يُفضَّل ضبط SESSION_SECRET بأمر supabase secrets set)
  return `wh|${env("SUPABASE_DB_URL") || ""}|${env("SUPABASE_URL") || ""}`;
}

let _key: CryptoKey | null = null;
async function hmacKey() {
  if (!_key) {
    _key = await crypto.subtle.importKey("raw", enc.encode(secret()), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  }
  return _key;
}

function b64url(b: Uint8Array): string {
  let s = "";
  for (const x of b) s += String.fromCharCode(x);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
function fromB64url(s: string): Uint8Array {
  const b = atob(s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4));
  return Uint8Array.from(b, (c) => c.charCodeAt(0));
}

async function sign(payload: string) {
  return b64url(new Uint8Array(await crypto.subtle.sign("HMAC", await hmacKey(), enc.encode(payload))));
}

export async function signSession(u: SessionUser): Promise<string> {
  const payload = b64url(enc.encode(JSON.stringify({ ...u, exp: Date.now() + SESSION_HOURS * 3600_000 })));
  return `${payload}.${await sign(payload)}`;
}

export async function readSession(token: string | undefined | null): Promise<SessionUser | null> {
  if (!token) return null;
  const [payload, sig] = token.split(".");
  if (!payload || !sig) return null;
  if (!safeEqual(enc.encode(sig), enc.encode(await sign(payload)))) return null;
  try {
    const d = JSON.parse(new TextDecoder().decode(fromB64url(payload)));
    if (!d.exp || d.exp < Date.now()) return null;
    return { id: d.id, username: d.username, name: d.name, role: d.role };
  } catch {
    return null;
  }
}
