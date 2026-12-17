// db.ts — الاتصال بقاعدة Supabase من داخل الـ Edge Function
// يستخدم postgres-js ويعرض نفس واجهة pg التي كُتب بها منطق البرنامج
// (c.query → { rows, rowCount }) حتى يبقى repo.ts كما هو تقريباً.
import postgres from "npm:postgres@3.4.5";

export const env = (k: string): string | undefined => {
  try {
    // deno-lint-ignore no-explicit-any
    const g = globalThis as any;
    return g.Deno?.env.get(k) ?? g.process?.env?.[k] ?? undefined;
  } catch {
    return undefined;
  }
};

// SUPABASE_DB_URL يضيفها Supabase تلقائياً لكل Edge Function
const DB_URL = env("SUPABASE_DB_URL") || env("DATABASE_URL") || "";

type Sql = ReturnType<typeof postgres>;
let _sql: Sql | null = null;

function sql(): Sql {
  if (!DB_URL) throw new Error("SUPABASE_DB_URL غير موجود في بيئة الدالة");
  if (!_sql) {
    _sql = postgres(DB_URL, {
      max: Number(env("DB_POOL_MAX") || 4),
      prepare: false, // متوافق مع Supavisor/pgbouncer
      idle_timeout: 60,
      connect_timeout: 10,
      onnotice: () => {},
    });
  }
  return _sql;
}

export type QueryResult = { rows: any[]; rowCount: number };
export type Db = { query: (text: string, params?: unknown[]) => Promise<QueryResult> };

/** مصفوفة JS → نص مصفوفة PostgreSQL ({...})؛ تُحوَّل بالـ cast في الاستعلام ($1::int[] / ::bool[] …) */
function pgArray(a: unknown[]): string {
  return "{" + a.map((x) => {
    if (x === null || x === undefined) return "NULL";
    if (typeof x === "boolean") return x ? "t" : "f";
    if (typeof x === "number") return Number.isFinite(x) ? String(x) : "NULL";
    return '"' + String(x).replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
  }).join(",") + "}";
}

const clean = (params: unknown[]) =>
  params.map((v) => (v === undefined ? null : Array.isArray(v) ? pgArray(v) : v));

function wrap(s: any): Db {
  return {
    async query(text: string, params: unknown[] = []) {
      const r = await s.unsafe(text, clean(params) as any[]);
      return { rows: Array.from(r as any[]), rowCount: Number((r as any).count ?? (r as any[]).length) };
    },
  };
}

/** استعلام قراءة مستقل (يمكن تشغيل عدة استعلامات معاً بـ Promise.all) */
export async function q(text: string, params: unknown[] = []): Promise<any[]> {
  return (await wrap(sql()).query(text, params)).rows;
}

/** تنفيذ مجموعة عمليات داخل معاملة واحدة */
export async function tx<T>(fn: (c: Db) => Promise<T>): Promise<T> {
  return (await sql().begin((t: any) => fn(wrap(t)))) as T;
}

/** قراءة بلا معاملة */
export async function read<T>(fn: (c: Db) => Promise<T>): Promise<T> {
  return fn(wrap(sql()));
}

export async function rows<T = any>(c: Db, text: string, params: unknown[] = []): Promise<T[]> {
  return (await c.query(text, params)).rows as T[];
}

export async function one<T = any>(c: Db, text: string, params: unknown[] = []): Promise<T | null> {
  return ((await c.query(text, params)).rows[0] as T) ?? null;
}

export async function scalar(c: Db, text: string, params: unknown[] = []): Promise<number> {
  const row = (await c.query(text, params)).rows[0];
  if (!row) return 0;
  return num(Object.values(row)[0]);
}

/** COUNT و NUMERIC تصل كنص — نوحّدها رقماً */
export function num(v: unknown): number {
  if (v === null || v === undefined || v === "") return 0;
  const n = typeof v === "number" ? v : Number(v);
  return Number.isFinite(n) ? n : 0;
}

export const r2 = (v: number) => Math.round((v + Number.EPSILON) * 100) / 100;
