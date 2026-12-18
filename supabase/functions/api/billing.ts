// billing.ts — الاشتراكات الشهرية والسنوية
//  • كل حساب (tenant) له اشتراك: خطة + مدة + تاريخ انتهاء.
//  • الحساب الجديد يحصل على تجربة مجانية تلقائياً عند أول طلب.
//  • عند الانتهاء يبقى العرض والتقارير متاحاً، وتُمنع الإضافة والتعديل.
//  • حساب صاحب المنصة (admin القديم أو OWNER_TENANTS) لا ينتهي ويدير كل الاشتراكات.
import { q, tx, one, rows, scalar, num, r2, env, type Db } from "./db.ts";
import { today, type Account } from "./repo.ts";

export type Plan = {
  id: string;
  name: string;
  monthly: number;
  yearly: number;
  max_warehouses: number; // 0 = بلا حد
  max_users: number; // 0 = بلا حد
};

export const DEFAULT_PLANS: Plan[] = [
  { id: "basic", name: "الأساسية", monthly: 49, yearly: 490, max_warehouses: 1, max_users: 2 },
  { id: "pro", name: "الاحترافية", monthly: 99, yearly: 990, max_warehouses: 0, max_users: 0 },
];

const TRIAL_PLAN: Plan = { id: "trial", name: "تجربة مجانية", monthly: 0, yearly: 0, max_warehouses: 0, max_users: 0 };

const fail = (m: string): never => {
  throw new Error(m);
};
const str = (v: unknown) => (v === null || v === undefined ? "" : String(v).trim());
const isDate = (s: string) => /^\d{4}-\d{2}-\d{2}$/.test(s);

/** إضافة أيام/أشهر لتاريخ نصي YYYY-MM-DD */
export function addDays(s: string, n: number) {
  const d = new Date(`${s}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}
export function addMonths(s: string, n: number) {
  const [y, m, d] = s.split("-").map(Number);
  const target = new Date(Date.UTC(y, m - 1 + n, 1, 12));
  const last = new Date(Date.UTC(target.getUTCFullYear(), target.getUTCMonth() + 1, 0, 12)).getUTCDate();
  target.setUTCDate(Math.min(d, last));
  return target.toISOString().slice(0, 10);
}
const daysBetween = (a: string, b: string) =>
  Math.round((Date.parse(`${b}T12:00:00Z`) - Date.parse(`${a}T12:00:00Z`)) / 86_400_000);

// ── الجداول: تُنشأ تلقائياً مرة واحدة لكل نسخة من الدالة ──
let _ready: Promise<void> | null = null;
export function ensureBillingTables(): Promise<void> {
  if (!_ready) {
    _ready = tx(async (c) => {
      await c.query("SELECT pg_advisory_xact_lock(774412)");
      await c.query(`CREATE TABLE IF NOT EXISTS subscriptions (
        tenant_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
        plan TEXT NOT NULL DEFAULT 'trial',
        period TEXT NOT NULL DEFAULT 'trial',
        expires_at TEXT NOT NULL,
        notes TEXT DEFAULT '',
        created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'),
        updated_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'))`);
      await c.query(`CREATE TABLE IF NOT EXISTS subscription_payments (
        id SERIAL PRIMARY KEY,
        tenant_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
        plan TEXT, period TEXT, months INTEGER DEFAULT 0,
        amount DOUBLE PRECISION DEFAULT 0,
        method TEXT, reference TEXT, note TEXT,
        old_expires TEXT, new_expires TEXT,
        created_by INTEGER,
        created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'))`);
      await c.query(`CREATE TABLE IF NOT EXISTS billing_settings (key TEXT PRIMARY KEY, value TEXT)`);
      await c.query("CREATE INDEX IF NOT EXISTS idx_sub_payments_tenant ON subscription_payments(tenant_id, id DESC)");
      for (const t of ["subscriptions", "subscription_payments", "billing_settings"]) {
        await c.query(`ALTER TABLE ${t} ENABLE ROW LEVEL SECURITY`);
      }
      // على Supabase فقط (الأدوار غير موجودة في PostgreSQL العادي)
      await c.query(`DO $$ BEGIN
        REVOKE ALL ON subscriptions, subscription_payments, billing_settings FROM anon, authenticated;
      EXCEPTION WHEN undefined_object THEN NULL; END $$`);
    }).catch((e) => {
      _ready = null;
      throw e;
    });
  }
  return _ready;
}

// ── الإعدادات (الأسعار وبيانات الدفع) يعدّلها صاحب المنصة من لوحة المالك ──
export type Settings = {
  trial_days: number;
  plans: Plan[];
  bank_name: string;
  account_name: string;
  iban: string;
  whatsapp: string;
  note: string;
};

let _settings: { v: Settings; t: number } | null = null;

export async function getSettings(): Promise<Settings> {
  if (_settings && Date.now() - _settings.t < 60_000) return _settings.v;
  await ensureBillingTables();
  const r = await q("SELECT key, value FROM billing_settings");
  const m = new Map(r.map((x: any) => [x.key, x.value as string]));
  let plans = DEFAULT_PLANS;
  try {
    const p = JSON.parse(m.get("plans") || "null");
    if (Array.isArray(p) && p.length) plans = p.map(normalizePlan);
  } catch { /* الافتراضي */ }
  const v: Settings = {
    trial_days: Math.max(0, Math.round(num(m.get("trial_days") ?? env("TRIAL_DAYS") ?? 14))),
    plans,
    bank_name: m.get("bank_name") || "",
    account_name: m.get("account_name") || "",
    iban: m.get("iban") || "",
    whatsapp: m.get("whatsapp") || "",
    note: m.get("note") || "",
  };
  _settings = { v, t: Date.now() };
  return v;
}

function normalizePlan(p: any): Plan {
  const id = str(p?.id).toLowerCase().replace(/[^a-z0-9_-]/g, "");
  if (!id || id === "trial") fail("معرّف خطة غير صالح");
  return {
    id,
    name: str(p?.name) || id,
    monthly: r2(Math.max(0, num(p?.monthly))),
    yearly: r2(Math.max(0, num(p?.yearly))),
    max_warehouses: Math.max(0, Math.round(num(p?.max_warehouses))),
    max_users: Math.max(0, Math.round(num(p?.max_users))),
  };
}

export async function saveSettings(d: any) {
  const plans = Array.isArray(d.plans) ? d.plans.map(normalizePlan) : (await getSettings()).plans;
  if (new Set(plans.map((p: Plan) => p.id)).size !== plans.length) fail("معرّفات الخطط مكررة");
  const vals: Record<string, string> = {
    trial_days: String(Math.max(0, Math.round(num(d.trial_days ?? 14)))),
    plans: JSON.stringify(plans),
    bank_name: str(d.bank_name),
    account_name: str(d.account_name),
    iban: str(d.iban).replace(/\s+/g, " "),
    whatsapp: str(d.whatsapp).replace(/[^\d]/g, ""),
    note: str(d.note),
  };
  await ensureBillingTables();
  await tx(async (c) => {
    for (const [k, v] of Object.entries(vals)) {
      await c.query(
        "INSERT INTO billing_settings (key, value) VALUES ($1,$2) ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value",
        [k, v],
      );
    }
  });
  _settings = null;
  return getSettings();
}

// ── صاحب المنصة ──
/** حساب صاحب المنصة: الحساب القديم (admin) أو المذكور في OWNER_TENANTS */
export function isPlatformTenant(acc: Account): boolean {
  if (acc.legacy) return true;
  const ids = (env("OWNER_TENANTS") || "").split(",").map((x) => parseInt(x, 10)).filter(Number.isFinite);
  return ids.includes(acc.tenant);
}
/** لوحة المالك: مشرف حساب صاحب المنصة فقط */
export function isPlatformOwner(acc: Account): boolean {
  return isPlatformTenant(acc) && acc.role === "admin";
}
export function assertOwner(acc: Account) {
  if (!isPlatformOwner(acc)) fail("هذه الصفحة لصاحب المنصة فقط");
}

// ── اشتراك الحساب ──
export type Sub = { tenant_id: number; plan: string; period: string; expires_at: string; notes: string; created_at: string };

const subCache = new Map<number, { v: Sub; t: number }>();
export const clearSubCache = (tenant?: number) => (tenant ? subCache.delete(tenant) : subCache.clear());

async function subRow(c: Db, tenant: number): Promise<Sub> {
  let s = await one<Sub>(c, "SELECT * FROM subscriptions WHERE tenant_id=$1", [tenant]);
  if (!s) {
    const st = await getSettings();
    await c.query(
      `INSERT INTO subscriptions (tenant_id, plan, period, expires_at, notes)
       VALUES ($1,'trial','trial',$2,'تجربة مجانية تلقائية') ON CONFLICT (tenant_id) DO NOTHING`,
      [tenant, addDays(today(), st.trial_days)],
    );
    s = await one<Sub>(c, "SELECT * FROM subscriptions WHERE tenant_id=$1", [tenant]);
  }
  return s!;
}

export async function getSub(tenant: number): Promise<Sub> {
  const hit = subCache.get(tenant);
  if (hit && Date.now() - hit.t < 30_000) return hit.v;
  await ensureBillingTables();
  const v = await tx((c) => subRow(c, tenant));
  subCache.set(tenant, { v, t: Date.now() });
  return v;
}

export const isExpired = (s: Sub) => today() > s.expires_at;
export const daysLeft = (s: Sub) => daysBetween(today(), s.expires_at);

export function planOf(s: Sub, st: Settings): Plan {
  if (s.plan === "trial") return TRIAL_PLAN;
  return st.plans.find((p) => p.id === s.plan) ?? { ...TRIAL_PLAN, id: s.plan, name: s.plan };
}

/** حدود الخطة عند إضافة مستودع أو مستخدم جديد */
export async function checkLimit(acc: Account, kind: "warehouse" | "user") {
  if (isPlatformTenant(acc)) return;
  const [s, st] = await Promise.all([getSub(acc.tenant), getSettings()]);
  const p = planOf(s, st);
  const max = kind === "warehouse" ? p.max_warehouses : p.max_users;
  if (!max) return;
  const used = kind === "warehouse"
    ? num((await q("SELECT COUNT(*) AS n FROM warehouses WHERE owner_id=$1", [acc.tenant]))[0]?.n)
    : num((await q("SELECT COUNT(*) AS n FROM users WHERE tenant_id=$1", [acc.tenant]))[0]?.n);
  if (used >= max) {
    fail(`خطة «${p.name}» تسمح بـ ${max} ${kind === "warehouse" ? "مستودع" : "مستخدم"} فقط — رقِّ اشتراكك من صفحة «اشتراكي»`);
  }
}

const PERIOD_NAME: Record<string, string> = { trial: "تجربة", monthly: "شهري", yearly: "سنوي", custom: "مخصص" };

/** بيانات صفحة «اشتراكي» */
export async function mySubscription(acc: Account) {
  const st = await getSettings();
  const platform = isPlatformTenant(acc);
  const s = await getSub(acc.tenant);
  const p = planOf(s, st);
  const [whs, users, payments] = await Promise.all([
    q("SELECT COUNT(*) AS n FROM warehouses WHERE owner_id=$1 OR ($2 AND owner_id IS NULL)", [acc.tenant, acc.legacy]),
    q("SELECT COUNT(*) AS n FROM users WHERE tenant_id=$1 OR ($2 AND tenant_id IS NULL)", [acc.tenant, acc.legacy]),
    q(`SELECT id, plan, period, months, amount, method, reference, note, old_expires, new_expires, created_at
       FROM subscription_payments WHERE tenant_id=$1 ORDER BY id DESC LIMIT 50`, [acc.tenant]),
  ]);
  const periodDays = s.period === "yearly" ? 365 : s.period === "monthly" ? 30 : Math.max(1, st.trial_days);
  return {
    tenant: acc.tenant,
    is_platform: platform,
    is_owner: isPlatformOwner(acc),
    plan: s.plan,
    plan_name: platform ? "حساب صاحب المنصة" : p.name,
    period: s.period,
    period_name: PERIOD_NAME[s.period] ?? s.period,
    period_days: periodDays,
    expires_at: platform ? null : s.expires_at,
    days_left: platform ? null : daysLeft(s),
    expired: platform ? false : isExpired(s),
    limits: platform ? { max_warehouses: 0, max_users: 0 } : { max_warehouses: p.max_warehouses, max_users: p.max_users },
    usage: { warehouses: num(whs[0]?.n), users: num(users[0]?.n) },
    plans: st.plans,
    trial_days: st.trial_days,
    pay: { bank_name: st.bank_name, account_name: st.account_name, iban: st.iban, whatsapp: st.whatsapp, note: st.note },
    payments,
  };
}

// ═══════════ لوحة المالك ═══════════

/** كل الحسابات مع اشتراكاتها */
export async function ownerAccounts(acc: Account) {
  assertOwner(acc);
  await ensureBillingTables();
  const L = acc.legacy ? acc.tenant : 0;
  const r = await q(
    `SELECT u.id AS tenant, u.username, u.name, u.created_at,
       (SELECT COUNT(*) FROM users x WHERE x.tenant_id=u.id OR (u.id=$1 AND x.tenant_id IS NULL)) AS users_count,
       (SELECT COUNT(*) FROM warehouses w WHERE w.owner_id=u.id OR (u.id=$1 AND w.owner_id IS NULL)) AS warehouses_count,
       (SELECT string_agg(w.name, '، ' ORDER BY w.id) FROM warehouses w
          WHERE w.owner_id=u.id OR (u.id=$1 AND w.owner_id IS NULL)) AS stores,
       (SELECT MAX(s2.date) FROM sales s2 JOIN warehouses w ON w.id=s2.warehouse_id
          WHERE w.owner_id=u.id OR (u.id=$1 AND w.owner_id IS NULL)) AS last_sale,
       (SELECT COALESCE(SUM(p.amount),0) FROM subscription_payments p WHERE p.tenant_id=u.id) AS paid_total,
       s.plan, s.period, s.expires_at, s.notes
     FROM users u LEFT JOIN subscriptions s ON s.tenant_id=u.id
     WHERE u.id=$1 OR u.tenant_id=u.id
     ORDER BY u.id DESC`,
    [L],
  );
  const st = await getSettings();
  const t = today();
  const month = t.slice(0, 7);
  const pays = await q(
    `SELECT COALESCE(SUM(amount),0) AS total,
            COALESCE(SUM(amount) FILTER (WHERE left(created_at,7)=$1),0) AS month
     FROM subscription_payments`,
    [month],
  );
  const accounts = r.map((x: any) => {
    const platform = x.tenant === L;
    const plan = x.plan ? planOf(x as Sub, st) : null;
    const left = x.expires_at ? daysBetween(t, x.expires_at) : null;
    const status = platform ? "platform" : !x.expires_at ? "new" : left! < 0 ? "expired" : x.plan === "trial" ? "trial" : "active";
    return {
      ...x,
      users_count: num(x.users_count),
      warehouses_count: num(x.warehouses_count),
      paid_total: num(x.paid_total),
      plan_name: platform ? "صاحب المنصة" : plan?.name ?? "—",
      period_name: PERIOD_NAME[x.period] ?? "",
      days_left: platform ? null : left,
      status,
    };
  });
  const count = (s: string) => accounts.filter((a: any) => a.status === s).length;
  return {
    accounts,
    plans: st.plans,
    stats: {
      total: accounts.filter((a: any) => a.status !== "platform").length,
      active: count("active"),
      trial: count("trial") + count("new"),
      expired: count("expired"),
      expiring: accounts.filter((a: any) => a.status === "active" && a.days_left !== null && a.days_left <= 7).length,
      revenue_total: num(pays[0]?.total),
      revenue_month: num(pays[0]?.month),
    },
  };
}

async function assertTenant(c: Db, tenant: number) {
  const u = await one(c, "SELECT id FROM users WHERE id=$1 AND (tenant_id=$1 OR tenant_id IS NULL)", [tenant]);
  if (!u) fail("الحساب غير موجود");
}

/** تسجيل دفعة وتمديد الاشتراك: من تاريخ الانتهاء إن لم ينتهِ، ومن اليوم إن انتهى */
export async function ownerExtend(acc: Account, d: any) {
  assertOwner(acc);
  await ensureBillingTables();
  const st = await getSettings();
  const tenant = parseInt(String(d.tenant_id), 10);
  if (!Number.isFinite(tenant)) fail("رقم الحساب غير صالح");
  const plan = st.plans.find((p) => p.id === str(d.plan));
  if (!plan) fail("اختر الخطة");
  const period = d.period === "yearly" ? "yearly" : "monthly";
  const count = Math.max(1, Math.min(60, Math.round(num(d.count) || 1)));
  const months = period === "yearly" ? 12 * count : count;
  const amount = d.amount === undefined || d.amount === null || d.amount === ""
    ? r2((period === "yearly" ? plan!.yearly : plan!.monthly) * count)
    : r2(Math.max(0, num(d.amount)));
  const res = await tx(async (c) => {
    await assertTenant(c, tenant);
    const s = await subRow(c, tenant);
    await c.query("SELECT 1 FROM subscriptions WHERE tenant_id=$1 FOR UPDATE", [tenant]);
    const t = today();
    const from = s.expires_at >= t && s.plan !== "trial" ? s.expires_at : t;
    const to = addMonths(from, months);
    await c.query(
      `UPDATE subscriptions SET plan=$1, period=$2, expires_at=$3,
         updated_at=to_char(now(), 'YYYY-MM-DD HH24:MI:SS') WHERE tenant_id=$4`,
      [plan!.id, period, to, tenant],
    );
    const p = await one(
      c,
      `INSERT INTO subscription_payments
         (tenant_id, plan, period, months, amount, method, reference, note, old_expires, new_expires, created_by)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11) RETURNING id`,
      [tenant, plan!.id, period, months, amount, str(d.method) || "تحويل بنكي", str(d.reference), str(d.note),
        s.expires_at, to, acc.id],
    );
    return { payment_id: p.id, from, expires_at: to, amount };
  });
  clearSubCache(tenant);
  return res;
}

/** تعديل مباشر (تصحيح أو هدية): الخطة وتاريخ الانتهاء */
export async function ownerSetSub(acc: Account, d: any) {
  assertOwner(acc);
  await ensureBillingTables();
  const st = await getSettings();
  const tenant = parseInt(String(d.tenant_id), 10);
  const plan = str(d.plan);
  if (plan !== "trial" && !st.plans.some((p) => p.id === plan)) fail("اختر الخطة");
  const expires = str(d.expires_at);
  if (!isDate(expires)) fail("تاريخ الانتهاء غير صالح");
  await tx(async (c) => {
    await assertTenant(c, tenant);
    await subRow(c, tenant);
    await c.query(
      `UPDATE subscriptions SET plan=$1, period=$2, expires_at=$3, notes=$4,
         updated_at=to_char(now(), 'YYYY-MM-DD HH24:MI:SS') WHERE tenant_id=$5`,
      [plan, plan === "trial" ? "trial" : (d.period === "yearly" ? "yearly" : d.period === "monthly" ? "monthly" : "custom"),
        expires, str(d.notes), tenant],
    );
  });
  clearSubCache(tenant);
  return true;
}

export async function ownerPayments(acc: Account, d: any) {
  assertOwner(acc);
  await ensureBillingTables();
  const tenant = parseInt(String(d.tenant_id ?? ""), 10);
  return q(
    `SELECT p.*, u.username, u.name FROM subscription_payments p LEFT JOIN users u ON u.id=p.tenant_id
     ${Number.isFinite(tenant) ? "WHERE p.tenant_id=$1" : ""} ORDER BY p.id DESC LIMIT 300`,
    Number.isFinite(tenant) ? [tenant] : [],
  );
}

/** حذف دفعة مسجّلة بالخطأ (لا يغيّر تاريخ الانتهاء — عدّله يدوياً إن لزم) */
export async function ownerDeletePayment(acc: Account, d: any) {
  assertOwner(acc);
  const id = parseInt(String(d.id), 10);
  await q("DELETE FROM subscription_payments WHERE id=$1", [id]);
  return true;
}

export async function ownerGetSettings(acc: Account) {
  assertOwner(acc);
  return getSettings();
}

export async function ownerSaveSettings(acc: Account, d: any) {
  assertOwner(acc);
  return saveSettings(d);
}

// للاستخدام الداخلي في الاختبارات
export const _internal = { rows, scalar };
