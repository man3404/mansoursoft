// index.ts — Edge Function «api»: نقطة واحدة لكل عمليات تطبيق MansourSoft (Flutter)
// الطلب: POST { fn, args }  + رأس x-session (رمز الجلسة)
//        POST { fn: "login", args: { username, password } }
//        POST { fn: "signup", args: { name, store, username, password } }
// الرد دائماً 200: { data } أو { error, auth?: true }
import { handle } from "./handler.ts";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-session",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// deno-lint-ignore no-explicit-any
(globalThis as any).Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  let body: any = {};
  try {
    body = await req.json();
  } catch {
    body = {};
  }
  const ip = req.headers.get("x-forwarded-for")?.split(",")[0].trim() || "local";
  const out = await handle(body, req.headers.get("x-session") || body?.token || "", ip);
  return new Response(JSON.stringify(out), {
    status: 200,
    headers: { ...CORS, "Content-Type": "application/json; charset=utf-8" },
  });
});
