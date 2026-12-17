// repo.ts — منطق database.py منقولاً إلى TypeScript (نفس نسخة الويب، يعمل داخل Supabase Edge Function)
// كل الدوال تعمل على نفس الجداول ونفس قواعد الحساب (الدفتر، التوزيع، التسلسلات).
import { tx, read, rows, one, scalar, num, r2, type Db, q, env } from "./db.ts";
import { hashPassword, verifyPassword, type SessionUser } from "./auth.ts";

// ──────────────────────────────────────────────
//  وسائل الدفع
// ──────────────────────────────────────────────
export const PAY_CASH = "مدفوع كاش";
export const PAY_CREDIT = "آجل";
export const PAY_BANK = "بنكي";
export const PAY_RETURN = "مرتجع";
export const STATUS_PAID = "مدفوعة";
export const STATUS_PENDING = "معلقة";

const CREDIT_ALIASES = new Set(["آجل", "اجل", "credit", "معلقة"]);
const BANK_ALIASES = new Set(["بنكي", "بنك", "تحويل بنكي", "شبكة", "فيزا", "بطاقة", "bank"]);

export function normalizePaymentMethod(m: unknown): string {
  const s = String(m ?? "").trim();
  if (CREDIT_ALIASES.has(s)) return PAY_CREDIT;
  if (BANK_ALIASES.has(s)) return PAY_BANK;
  return PAY_CASH;
}

// الدفعات "الحقيقية" فقط (نفس شرط database.py)
const REAL_PAYMENT = `(note IS NULL OR (note NOT LIKE 'دفعة تلقائية%' AND note NOT LIKE 'سداد فاتورة%'))`;
const IS_CREDIT = `payment_method IN ('آجل','اجل')`;

// الخادم يعمل بتوقيت UTC، فنحسب "اليوم" بتوقيت المحل (APP_TZ، الافتراضي الرياض)
const APP_TZ = env("APP_TZ") || "Asia/Riyadh";
export const today = () => {
  try {
    return new Intl.DateTimeFormat("en-CA", { timeZone: APP_TZ, year: "numeric", month: "2-digit", day: "2-digit" }).format(new Date());
  } catch {
    return new Date().toISOString().slice(0, 10);
  }
};
/** إضافة أيام لتاريخ نصي YYYY-MM-DD */
const addDays = (s: string, n: number) => {
  const d = new Date(`${s}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
};
const NOW_SQL = "to_char(now(), 'YYYY-MM-DD HH24:MI:SS')";

// ──────────────────────────────────────────────
//  عمليات جماعية: أمر SQL واحد بدل أمر لكل صنف (كل أمر رحلة كاملة للقاعدة)
// ──────────────────────────────────────────────
/** إدراج عدة صفوف بأمر واحد. types: نوع كل عمود في PostgreSQL (int, text, float8, bool) */
async function insertMany(c: Db, table: string, cols: string[], types: string[], data: unknown[][]) {
  if (!data.length) return;
  const arrays = cols.map((_, i) => data.map((r) => r[i] ?? null));
  const args = types.map((t, i) => `$${i + 1}::${t}[]`).join(", ");
  await c.query(
    `INSERT INTO ${table} (${cols.join(", ")})
     SELECT ${cols.map((_, i) => `v.c${i}`).join(", ")}
     FROM unnest(${args}) WITH ORDINALITY AS v(${cols.map((_, i) => `c${i}`).join(", ")}, ord)
     ORDER BY v.ord`,
    arrays,
  );
}

type StockOp = "add" | "sub" | "sub0"; // sub0: خصم لا ينزل تحت الصفر
const STOCK_EXPR: Record<StockOp, string> = {
  add: "p.quantity + v.q", sub: "p.quantity - v.q", sub0: "GREATEST(0, p.quantity - v.q)",
};

/** تعديل كميات عدة منتجات (بالمعرّف) بأمر واحد — الكميات مجمّعة لكل منتج */
async function stockById(c: Db, wid: number, m: Map<number, number>, op: StockOp, touch = true) {
  const ids = [...m.keys()];
  if (!ids.length) return;
  await c.query(`UPDATE products p SET quantity = ${STOCK_EXPR[op]}${touch ? `, updated_at=${NOW_SQL}` : ""}
    FROM unnest($1::int[], $2::float8[]) AS v(id, q) WHERE p.id = v.id AND p.warehouse_id = $3`,
    [ids, ids.map((k) => m.get(k)), wid]);
}

/** نفس السابق للأصناف التي لا معرّف لها (بالكود) */
async function stockByCode(c: Db, wid: number, m: Map<string, number>, op: StockOp, touch = true) {
  const codes = [...m.keys()];
  if (!codes.length) return;
  await c.query(`UPDATE products p SET quantity = ${STOCK_EXPR[op]}${touch ? `, updated_at=${NOW_SQL}` : ""}
    FROM unnest($1::text[], $2::float8[]) AS v(code, q) WHERE p.warehouse_id = $3 AND p.code = v.code`,
    [codes, codes.map((k) => m.get(k)), wid]);
}

function addTo<K>(m: Map<K, number>, k: K, v: number) {
  m.set(k, (m.get(k) || 0) + v);
}

function fail(msg: string): never {
  throw new Error(msg);
}
const str = (v: unknown) => (v === null || v === undefined ? "" : String(v)).trim();
const int = (v: unknown) => {
  const n = parseInt(String(v), 10);
  if (!Number.isFinite(n)) fail("معرّف غير صالح");
  return n;
};

// ──────────────────────────────────────────────
//  المستخدمون وكلمات المرور
// ──────────────────────────────────────────────
export async function login(username: string, password: string): Promise<SessionUser | null> {
  return tx(async (c) => {
    const u = await one(c, `SELECT id, username, name, role, password FROM users
      WHERE lower(username)=lower($1) ORDER BY (username=$1) DESC, id LIMIT 1`, [username]);
    if (!u) return null;
    const [ok, legacy] = await verifyPassword(password, u.password);
    if (!ok) return null;
    if (legacy) await c.query("UPDATE users SET password=$1 WHERE id=$2", [await hashPassword(password), u.id]);
    return { id: u.id, username: u.username, name: u.name || u.username, role: u.role || "user" };
  });
}

// ──────────────────────────────────────────────
//  الحسابات المستقلة (كل مستخدم مسجَّل = حساب له بياناته)
// ──────────────────────────────────────────────
//  users.tenant_id     → رقم الحساب الذي ينتمي إليه المستخدم (صاحب الحساب = نفسه)
//  warehouses.owner_id → رقم الحساب المالك للمستودع
//  القيم الفارغة (بيانات نسخة سطح المكتب القديمة) تتبع حساب المستخدم admin.
//  كل الجداول الأخرى مربوطة بـ warehouse_id، فعزل المستودع يعزل كل شيء.
export type Account = SessionUser & { tenant: number; legacy: boolean; owner: boolean };

// ──────────────────────────────────────────────
//  ذاكرة مؤقتة للحساب والصلاحيات: كانت 4 استعلامات تتكرر قبل كل طلب
//  (~400ms مع قاعدة بعيدة مثل Supabase). تُمسح فوراً عند أي تعديل على
//  المستخدمين أو المستودعات، وتنتهي تلقائياً بعد AUTH_TTL.
// ──────────────────────────────────────────────
const AUTH_TTL = 30_000;
type Cached<T> = { v: T; t: number };
type AuthCache = { legacy?: Cached<number>; acc: Map<number, Cached<Account | null>>; wh: Map<string, number> };
const gc = globalThis as typeof globalThis & { __msAuth?: AuthCache };
const authCache = (): AuthCache => (gc.__msAuth ??= { acc: new Map(), wh: new Map() });
const fresh = (t: number) => Date.now() - t < AUTH_TTL;

/** يُستدعى بعد أي تعديل على المستخدمين أو المستودعات */
export function invalidateAuthCache() {
  gc.__msAuth = { acc: new Map(), wh: new Map() };
}

const LEGACY_SQL = `COALESCE(
      (SELECT id FROM users WHERE username='admin' LIMIT 1),
      (SELECT MIN(id) FROM users WHERE role='admin' AND tenant_id IS NULL))`;

async function legacyTenantId(c: Db): Promise<number> {
  const k = authCache();
  if (k.legacy && fresh(k.legacy.t)) return k.legacy.v;
  const r = await one(c, `SELECT ${LEGACY_SQL} AS id`);
  k.legacy = { v: r?.id ?? 0, t: Date.now() };
  return k.legacy.v;
}

/** معرّف الحساب القديم من الذاكرة المؤقتة (أو من القاعدة دون حجز اتصال) */
async function legacyId(): Promise<number> {
  const k = authCache();
  if (k.legacy && fresh(k.legacy.t)) return k.legacy.v;
  const r = (await q(`SELECT ${LEGACY_SQL} AS id`))[0];
  k.legacy = { v: r?.id ?? 0, t: Date.now() };
  return k.legacy.v;
}

/** يحمّل المستخدم (من الذاكرة المؤقتة إن وُجد — المحذوف يفقد الدخول فور حذفه). */
export async function loadAccount(id: number): Promise<Account | null> {
  const k = authCache();
  const hit = k.acc.get(id);
  if (hit && fresh(hit.t)) return hit.v;
  const acc = await read(async (c) => {
    // استعلام واحد: المستخدم + معرّف الحساب القديم
    const u = await one(c, `SELECT id, username, name, role, tenant_id, ${LEGACY_SQL} AS legacy_id
      FROM users WHERE id=$1`, [id]);
    if (!u) return null;
    const L = num(u.legacy_id);
    k.legacy = { v: L, t: Date.now() };
    const tenant = u.tenant_id ?? L;
    return { id: u.id, username: u.username, name: u.name || u.username, role: u.role || "user",
      tenant, legacy: tenant === L, owner: tenant === u.id } as Account;
  });
  k.acc.set(id, { v: acc, t: Date.now() });
  return acc;
}

/** التحقق من أن المستودع يخص حساب المستخدم. */
export async function assertWarehouse(acc: Account, wid: number) {
  const k = authCache();
  const key = `${acc.tenant}:${wid}`;
  const t = k.wh.get(key);
  if (t && fresh(t)) return;
  const ok = await read(async (c) => {
    const L = await legacyTenantId(c);
    return one(c, "SELECT 1 FROM warehouses WHERE id=$1 AND COALESCE(owner_id,$2)=$3", [wid, L, acc.tenant]);
  });
  if (!ok) fail("لا تملك صلاحية على هذا المستودع");
  k.wh.set(key, Date.now()); // نخزّن النجاح فقط
}

const USERNAME_RE = /^[A-Za-z0-9_.@-]{3,40}$/;

/** تسجيل حساب جديد: مستخدم مشرف على حسابه + مستودع خاص به. */
export async function signup(d: any): Promise<SessionUser> {
  const username = str(d.username).toLowerCase();
  const name = str(d.name);
  const password = String(d.password ?? "");
  const store = str(d.store) || "مستودعي";
  if (!name) fail("الاسم مطلوب");
  if (!USERNAME_RE.test(username)) fail("اسم المستخدم: 3 أحرف على الأقل، حروف إنجليزية وأرقام فقط");
  if (password.length < 6) fail("كلمة المرور 6 أحرف على الأقل");
  const hashed = await hashPassword(password);
  return tx(async (c) => {
    const ex = await one(c, "SELECT 1 FROM users WHERE lower(username)=$1", [username]);
    if (ex) fail("اسم المستخدم مستخدم مسبقاً — اختر اسماً آخر");
    const u = await one(c, "INSERT INTO users (username, password, name, role) VALUES ($1,$2,$3,'admin') RETURNING id",
      [username, hashed, name]);
    await c.query("UPDATE users SET tenant_id=$1 WHERE id=$1", [u.id]);
    await c.query("INSERT INTO warehouses (name, location, owner_id) VALUES ($1, $2, $3)", [store, str(d.location), u.id]);
    return { id: u.id, username, name, role: "admin" };
  });
}

/** كلمة مرور الإجراءات الحساسة (تعديل/حذف) = كلمة مرور صاحب الحساب. */
export async function verifyActionPassword(password: string, tenant: number): Promise<boolean> {
  if (!password || !tenant) return false;
  const r = await read((c) => one(c, "SELECT password FROM users WHERE id=$1", [tenant]));
  return !!r && (await verifyPassword(password, r.password))[0];
}

export async function requireActionPassword(password: unknown, acc: Account) {
  if (!(await verifyActionPassword(str(password), acc.tenant))) fail("كلمة مرور صاحب الحساب غير صحيحة");
}

export async function changePassword(user: SessionUser, oldPw: string, newPw: string) {
  return tx(async (c) => {
    const u = await one(c, "SELECT password FROM users WHERE id=$1", [user.id]);
    if (!u || !(await verifyPassword(oldPw, u.password))[0]) fail("كلمة المرور الحالية غير صحيحة");
    if (!newPw || newPw.length < 4) fail("كلمة المرور الجديدة يجب أن تكون 4 أحرف على الأقل");
    await c.query("UPDATE users SET password=$1 WHERE id=$2", [await hashPassword(newPw), user.id]);
    return true;
  });
}

export async function listUsers(acc: Account) {
  return read(async (c) => {
    const L = await legacyTenantId(c);
    return rows(c, `SELECT id, username, name, role, created_at, (id = $2) AS is_owner
      FROM users WHERE COALESCE(tenant_id,$1)=$2 ORDER BY id`, [L, acc.tenant]);
  });
}

/** مستخدمو الحساب (موظفون) — يُضافون داخل حساب صاحبهم فقط. */
export async function saveUser(acc: Account, d: any) {
  const newHash = str(d.password).length >= 4 ? await hashPassword(str(d.password)) : "";
  return tx(async (c) => {
    const L = await legacyTenantId(c);
    const username = str(d.username);
    if (!USERNAME_RE.test(username)) fail("اسم المستخدم: 3 أحرف على الأقل، حروف إنجليزية وأرقام فقط");
    const role = d.role === "admin" ? "admin" : "user";
    const dup = await one(c, "SELECT 1 FROM users WHERE lower(username)=lower($1) AND id<>$2", [username, d.id ? int(d.id) : 0]);
    if (dup) fail("اسم المستخدم مستخدم مسبقاً");
    if (d.id) {
      const id = int(d.id);
      const mine = await one(c, "SELECT id FROM users WHERE id=$1 AND COALESCE(tenant_id,$2)=$3", [id, L, acc.tenant]);
      if (!mine) fail("المستخدم غير موجود في حسابك");
      // صاحب الحساب يبقى مشرفاً دائماً
      await c.query("UPDATE users SET username=$1, name=$2, role=$3 WHERE id=$4",
        [username, str(d.name), id === acc.tenant ? "admin" : role, id]);
      if (str(d.password)) {
        if (str(d.password).length < 4) fail("كلمة المرور 4 أحرف على الأقل");
        await c.query("UPDATE users SET password=$1 WHERE id=$2", [newHash, id]);
      }
      return id;
    }
    if (str(d.password).length < 4) fail("كلمة المرور 4 أحرف على الأقل");
    const r = await one(c, "INSERT INTO users (username, password, name, role, tenant_id) VALUES ($1,$2,$3,$4,$5) RETURNING id",
      [username, newHash, str(d.name), role, acc.tenant]);
    return r.id;
  });
}

export async function deleteUser(acc: Account, id: number) {
  if (id === acc.id) fail("لا يمكنك حذف حسابك الحالي");
  if (id === acc.tenant) fail("لا يمكن حذف صاحب الحساب");
  return tx(async (c) => {
    const L = await legacyTenantId(c);
    const r = await c.query("DELETE FROM users WHERE id=$1 AND COALESCE(tenant_id,$2)=$3", [id, L, acc.tenant]);
    if (!r.rowCount) fail("المستخدم غير موجود في حسابك");
  });
}

// ──────────────────────────────────────────────
//  المستودعات (مستودعات الحساب فقط)
// ──────────────────────────────────────────────
export const getWarehouses = (acc: Account) =>
  read(async (c) => rows(c, "SELECT id, name, location, created_at FROM warehouses WHERE COALESCE(owner_id,$1)=$2 ORDER BY id",
    [await legacyTenantId(c), acc.tenant]));

export async function saveWarehouse(acc: Account, d: any) {
  const name = str(d.name);
  if (!name) fail("اسم المستودع مطلوب");
  return tx(async (c) => {
    const L = await legacyTenantId(c);
    if (d.id) {
      const r = await c.query("UPDATE warehouses SET name=$1, location=$2 WHERE id=$3 AND COALESCE(owner_id,$4)=$5",
        [name, str(d.location), int(d.id), L, acc.tenant]);
      if (!r.rowCount) fail("المستودع غير موجود في حسابك");
      return int(d.id);
    }
    const r = await one(c, "INSERT INTO warehouses (name, location, owner_id) VALUES ($1,$2,$3) RETURNING id",
      [name, str(d.location), acc.legacy ? null : acc.tenant]);
    return r.id;
  });
}

export async function deleteWarehouse(acc: Account, id: number) {
  return tx(async (c) => {
    const L = await legacyTenantId(c);
    const n = await scalar(c, "SELECT COUNT(*) FROM warehouses WHERE COALESCE(owner_id,$1)=$2", [L, acc.tenant]);
    if (n <= 1) fail("لا يمكن حذف المستودع الوحيد في حسابك");
    const r = await c.query("DELETE FROM warehouses WHERE id=$1 AND COALESCE(owner_id,$2)=$3", [id, L, acc.tenant]);
    if (!r.rowCount) fail("المستودع غير موجود في حسابك");
  });
}

/** لاحقة ترقيم المستندات: الحساب القديم يبقى INV-000001، والحسابات الجديدة INV12-000001. */
async function docSuffix(c: Db, wid: number): Promise<string> {
  const w = await one(c, "SELECT owner_id FROM warehouses WHERE id=$1", [wid]);
  const L = await legacyTenantId(c);
  const t = w?.owner_id ?? L;
  return t === L ? "" : String(t);
}

// ──────────────────────────────────────────────
//  المنتجات
// ──────────────────────────────────────────────
export async function getProducts(wid: number, search = "") {
  return read(async (c) => {
    const s = str(search);
    if (s) {
      const like = `%${s}%`;
      return rows(c, `SELECT * FROM products WHERE warehouse_id=$1
        AND (name ILIKE $2 OR code ILIKE $2 OR category ILIKE $2 OR CAST(id AS TEXT)=$3) ORDER BY name`, [wid, like, s]);
    }
    return rows(c, "SELECT * FROM products WHERE warehouse_id=$1 ORDER BY name", [wid]);
  });
}

export async function saveProduct(wid: number, d: any) {
  const name = str(d.name);
  if (!name) fail("اسم المنتج مطلوب");
  const price = num(d.price);
  const sale = num(d.sale_price) || r2(price * 1.05);
  const vals = [str(d.code), name, str(d.category), price, sale, num(d.quantity), num(d.min_stock), str(d.unit)];
  return tx(async (c) => {
    const code = vals[0] as string;
    if (code) {
      const dup = await one(c, "SELECT id FROM products WHERE warehouse_id=$1 AND code=$2 AND id<>$3",
        [wid, code, d.id ? int(d.id) : 0]);
      if (dup) fail(`الكود ${code} مستخدم لمنتج آخر`);
    }
    if (d.id) {
      await c.query(`UPDATE products SET code=$1, name=$2, category=$3, price=$4, sale_price=$5,
        quantity=$6, min_stock=$7, unit=$8, updated_at=${NOW_SQL} WHERE id=$9 AND warehouse_id=$10`,
        [...vals, int(d.id), wid]);
      return int(d.id);
    }
    const r = await one(c, `INSERT INTO products (warehouse_id, code, name, category, price, sale_price,
      quantity, min_stock, unit) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9) RETURNING id`, [wid, ...vals]);
    return r.id;
  });
}

export const deleteProduct = (wid: number, id: number) =>
  tx((c) => c.query("DELETE FROM products WHERE id=$1 AND warehouse_id=$2", [id, wid]));

export async function adjustStock(wid: number, id: number, delta: number) {
  return tx((c) => c.query(`UPDATE products SET quantity=GREATEST(0, quantity+$1), updated_at=${NOW_SQL}
    WHERE id=$2 AND warehouse_id=$3`, [num(delta), id, wid]));
}

export const getCategories = (wid: number) =>
  read(async (c) => (await rows(c, `SELECT DISTINCT category FROM products WHERE warehouse_id=$1
    AND category IS NOT NULL AND category<>'' ORDER BY category`, [wid])).map((r) => r.category));

// ──────────────────────────────────────────────
//  الترقيم
// ──────────────────────────────────────────────
async function nextDocumentNo(c: Db, docType: string, prefix: string, wid: number) {
  const sfx = await docSuffix(c, wid);
  const r = await one(c, `INSERT INTO document_sequences (doc_type, last_number) VALUES ($1, 1)
    ON CONFLICT (doc_type) DO UPDATE SET last_number = document_sequences.last_number + 1
    RETURNING last_number`, [sfx ? `${docType}@${sfx}` : docType]);
  return `${prefix}${sfx}-${String(r.last_number).padStart(6, "0")}`;
}

async function syncDocumentSequence(c: Db, docType: string, invoiceNo: string) {
  const prefix = docType === "sales" ? "INV-" : "PUR-";
  if (!invoiceNo.startsWith(prefix)) return;
  const n = parseInt(invoiceNo.split("-")[1], 10);
  if (!Number.isFinite(n)) return;
  await c.query(`INSERT INTO document_sequences (doc_type, last_number) VALUES ($1,$2)
    ON CONFLICT (doc_type) DO UPDATE SET last_number = GREATEST(document_sequences.last_number, excluded.last_number)`,
    [docType, n]);
}

// ──────────────────────────────────────────────
//  دفتر العميل
// ──────────────────────────────────────────────
async function customerLedger(c: Db, wid: number, customer: string) {
  const x = await one(c, `SELECT
    (SELECT COALESCE(SUM(total - COALESCE(discount,0)),0) FROM sales
      WHERE warehouse_id=$1 AND customer=$2 AND ${IS_CREDIT}) AS ajal,
    (SELECT COALESCE(SUM(amount),0) FROM customer_payments
      WHERE warehouse_id=$1 AND customer=$2 AND ${REAL_PAYMENT}) AS paid`, [wid, customer]);
  const totalAjal = num(x.ajal), totalPaid = num(x.paid);
  return { totalAjal, totalPaid, netDebt: r2(totalAjal - totalPaid) };
}

/** يوزّع الدفعات على الفواتير الآجلة بالأقدم فالأحدث ويضبط remaining والحالة. */
async function reallocatePayments(c: Db, wid: number, customer: string) {
  if (!customer) return;
  const invs = await rows(c, `SELECT id, (total - COALESCE(discount,0)) AS net, remaining, status,
      (SELECT COALESCE(SUM(amount),0) FROM customer_payments
        WHERE warehouse_id=$1 AND customer=$2 AND ${REAL_PAYMENT}) AS pool
    FROM sales WHERE warehouse_id=$1 AND customer=$2 AND ${IS_CREDIT} ORDER BY date ASC, id ASC`, [wid, customer]);
  if (!invs.length) return;
  let pool = num(invs[0].pool);
  const ids: number[] = [], rem: number[] = [], st: string[] = [];
  for (const inv of invs) {
    const net = num(inv.net);
    const applied = Math.min(pool, net);
    pool -= applied;
    const rest = r2(net - applied);
    const status = rest <= 0 ? STATUS_PAID : STATUS_PENDING;
    if (inv.remaining === null || num(inv.remaining) !== rest || inv.status !== status) {
      ids.push(inv.id); rem.push(rest); st.push(status);
    }
  }
  // تحديث كل الفواتير المتغيّرة بأمر واحد
  if (ids.length) {
    await c.query(`UPDATE sales s SET remaining = v.r, status = v.st
      FROM unnest($1::int[], $2::float8[], $3::text[]) AS v(id, r, st) WHERE s.id = v.id`, [ids, rem, st]);
  }
}

async function consumeCustomerPayments(c: Db, wid: number, customer: string, amount: number) {
  amount = r2(amount);
  if (amount <= 0) return;
  const ps = await rows(c, `SELECT id, amount FROM customer_payments
    WHERE warehouse_id=$1 AND customer=$2 AND ${REAL_PAYMENT}
    ORDER BY (COALESCE(payment_type,'') = 'مرتجع') ASC, date ASC, id ASC`, [wid, customer]);
  // قيود المرتجع تُستهلك أخيراً: فهي مرتبطة بفاتورة ما زالت قائمة، وإلغاء المرتجع لاحقاً يحتاج قيده
  const del: number[] = [];
  let upd: [number, number] | null = null;
  for (const p of ps) {
    if (amount <= 0.009) break;
    const amt = r2(num(p.amount));
    if (amt <= amount + 0.009) {
      del.push(p.id);
      amount = r2(amount - amt);
    } else {
      upd = [r2(amt - amount), p.id];
      amount = 0;
    }
  }
  if (del.length) await c.query("DELETE FROM customer_payments WHERE id = ANY($1::int[])", [del]);
  if (upd) await c.query("UPDATE customer_payments SET amount=$1 WHERE id=$2", upd);
}

// ──────────────────────────────────────────────
//  المبيعات
// ──────────────────────────────────────────────
/** يجمع صفوف البنود حسب رقم الفاتورة */
function groupBy(rs: any[], key: string) {
  const map = new Map<number, any[]>();
  for (const r of rs) {
    if (!map.has(r[key])) map.set(r[key], []);
    map.get(r[key])!.push(r);
  }
  return map;
}

/** بنود الفواتير التي يعيدها استعلام فرعي (يُشغَّل بالتوازي مع استعلام الفواتير نفسه) */
const SALE_ITEMS_OF = (subquery: string) => `SELECT si.sale_id, si.id, si.product_id, si.code, si.name, si.price, si.cost,
      si.quantity, si.total, si.profit, COALESCE(NULLIF(si.unit,''), p.unit, '') AS unit
    FROM sale_items si LEFT JOIN products p ON p.id = si.product_id
    WHERE si.sale_id IN (${subquery}) ORDER BY si.id`;

async function saleItemsMap(c: Db, ids: number[]) {
  const map = new Map<number, any[]>();
  if (!ids.length) return map;
  const rs = await rows(c, `SELECT si.sale_id, si.id, si.product_id, si.code, si.name, si.price, si.cost,
      si.quantity, si.total, si.profit, COALESCE(NULLIF(si.unit,''), p.unit, '') AS unit
    FROM sale_items si LEFT JOIN products p ON p.id = si.product_id
    WHERE si.sale_id = ANY($1::int[]) ORDER BY si.id`, [ids]);
  for (const r of rs) {
    if (!map.has(r.sale_id)) map.set(r.sale_id, []);
    map.get(r.sale_id)!.push(r);
  }
  return map;
}

export async function getSalesFiltered(wid: number, o: any = {}) {
  const limit = Math.max(1, Math.min(int(o.limit ?? 50), 1000));
  const offset = Math.max(0, int(o.offset ?? 0));
  {
    const cond = ["warehouse_id = $1"];
    const p: unknown[] = [wid];
    if (str(o.search)) {
      p.push(`%${str(o.search)}%`);
      cond.push(`(customer ILIKE $${p.length} OR phone ILIKE $${p.length} OR invoice_no ILIKE $${p.length})`);
    }
    if (o.date_from && o.date_to) {
      p.push(o.date_from, o.date_to);
      cond.push(`date BETWEEN $${p.length - 1} AND $${p.length}`);
    }
    if (o.method) {
      p.push(normalizePaymentMethod(o.method));
      cond.push(`payment_method = $${p.length}`);
    }
    if (o.unpaid) cond.push(`${IS_CREDIT} AND COALESCE(remaining,0) > 0`);
    const where = cond.join(" AND ");
    const n = p.length;
    const [agg, list, items] = await Promise.all([
      q(`SELECT COUNT(*) AS cnt, COALESCE(SUM(total - COALESCE(discount,0)),0) AS amount,
        COALESCE(SUM(profit),0) AS profit FROM sales WHERE ${where}`, p).then((r) => r[0]),
      q(`SELECT * FROM sales WHERE ${where} ORDER BY date DESC, id DESC
        LIMIT $${n + 1} OFFSET $${n + 2}`, [...p, limit, offset]),
      q(SALE_ITEMS_OF(`SELECT id FROM sales WHERE ${where} ORDER BY date DESC, id DESC
        LIMIT $${n + 1} OFFSET $${n + 2}`), [...p, limit, offset]).then((r) => groupBy(r, "sale_id")),
    ]);
    for (const r of list) r.items = items.get(r.id) || [];
    return { rows: list, total: num(agg.cnt), sum: num(agg.amount), profit: num(agg.profit) };
  }
}

export async function getSale(wid: number, id: number) {
  return read(async (c) => {
    const s = await one(c, "SELECT * FROM sales WHERE id=$1 AND warehouse_id=$2", [id, wid]);
    if (!s) return null;
    s.items = (await saleItemsMap(c, [id])).get(id) || [];
    s.returns_count = await scalar(c, "SELECT COUNT(*) FROM sale_returns WHERE sale_id=$1", [id]);
    return s;
  });
}

/** يبني بنود الفاتورة من المنتجات المخزّنة (التكلفة والكود والاسم من القاعدة لا من المتصفح). */
/** كل المنتجات المطلوبة باستعلام واحد */
async function productsMap(c: Db, wid: number, items: any[], cols: string) {
  const ids = [...new Set((items || []).filter((it) => it.product_id && num(it.quantity) > 0).map((it) => int(it.product_id)))];
  if (!ids.length) return new Map<number, any>();
  const rs = await rows(c, `SELECT ${cols} FROM products WHERE id = ANY($1::int[]) AND warehouse_id=$2`, [ids, wid]);
  return new Map<number, any>(rs.map((p) => [p.id, p]));
}

async function buildSaleLines(c: Db, wid: number, items: any[]) {
  const lines: any[] = [];
  const prods = await productsMap(c, wid, items, "id, code, name, price, unit");
  for (const it of items || []) {
    const qty = num(it.quantity);
    if (qty <= 0) continue;
    const price = num(it.price);
    let code = str(it.code), name = str(it.name), cost = num(it.cost), unit = str(it.unit), pid: number | null = null;
    if (it.product_id) {
      const p = prods.get(int(it.product_id));
      if (!p) fail("أحد المنتجات غير موجود في هذا المستودع");
      pid = p.id; code = p.code || ""; name = p.name; cost = num(p.price); unit = p.unit || "";
    }
    if (!name) fail("اسم الصنف مطلوب");
    lines.push({
      product_id: pid, code, name, unit, price, cost, quantity: qty,
      total: r2(qty * price), profit: r2(qty * (price - cost)),
    });
  }
  if (!lines.length) fail("أضف صنفاً واحداً على الأقل");
  return lines;
}

async function insertSaleItems(c: Db, saleId: number, lines: any[]) {
  await insertMany(c, "sale_items",
    ["sale_id", "product_id", "code", "name", "price", "cost", "quantity", "total", "profit", "unit"],
    ["int", "int", "text", "text", "float8", "float8", "float8", "float8", "float8", "text"],
    lines.map((l) => [saleId, l.product_id, l.code, l.name, l.price, l.cost, l.quantity, l.total, l.profit, l.unit]));
}

/** add_sale_with_credit_check — يحترم وسيلة الدفع، والآجل يدخل دفتر العميل. */
export async function createSale(wid: number, d: any) {
  return tx(async (c) => {
    const method = normalizePaymentMethod(d.payment_method);
    const isCredit = method === PAY_CREDIT;
    let customer = str(d.customer);
    if (!customer) {
      if (isCredit) fail("اسم العميل مطلوب للبيع الآجل");
      customer = "عميل نقدي";
    }
    const lines = await buildSaleLines(c, wid, d.items);
    const total = r2(lines.reduce((s, l) => s + l.total, 0));
    const discount = r2(Math.max(0, num(d.discount)));
    if (discount > total) fail("الخصم أكبر من قيمة الفاتورة");
    const net = r2(total - discount);
    const profit = r2(lines.reduce((s, l) => s + l.profit, 0) - discount);

    const before = await customerLedger(c, wid, customer);
    const currentCredit = Math.max(0, -before.netDebt);

    const invoiceNo = str(d.invoice_no) || (await nextDocumentNo(c, "sales", "INV", wid));
    const s = await one(c, `INSERT INTO sales (warehouse_id, invoice_no, customer, phone, date,
      total, discount, remaining, profit, payment_method, status, notes)
      VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12) RETURNING id`,
      [wid, invoiceNo, customer, str(d.phone), str(d.date) || today(), total, discount,
       isCredit ? net : 0, profit, method, isCredit ? STATUS_PENDING : STATUS_PAID, str(d.notes)]);
    if (str(d.invoice_no)) await syncDocumentSequence(c, "sales", invoiceNo);

    await insertSaleItems(c, s.id, lines);
    const sold = new Map<number, number>();
    for (const l of lines) if (l.product_id) addTo(sold, l.product_id, l.quantity);
    await stockById(c, wid, sold, "sub");
    if (isCredit) await reallocatePayments(c, wid, customer);
    if (str(d.phone)) {
      await c.query("UPDATE sales SET phone=$1 WHERE warehouse_id=$2 AND customer=$3 AND (phone IS NULL OR phone='')",
        [str(d.phone), wid, customer]);
    }
    const after = await customerLedger(c, wid, customer);
    return {
      sale_id: s.id, invoice_no: invoiceNo, payment_method_used: method,
      credit_used: isCredit ? r2(Math.min(net, currentCredit)) : 0,
      remaining_debt: Math.max(0, after.netDebt), remaining_credit: Math.max(0, -after.netDebt),
    };
  });
}

async function saleHasReturns(c: Db, id: number) {
  return (await scalar(c, "SELECT COUNT(*) FROM sale_returns WHERE sale_id=$1", [id])) > 0;
}

/** تعديل فاتورة مع ضبط المخزون بالفرق (update_sale_with_stock) — الفرق يُحسب في الخادم. */
export async function updateSale(wid: number, id: number, d: any) {
  return tx(async (c) => {
    const old = await one(c, "SELECT * FROM sales WHERE id=$1 AND warehouse_id=$2 FOR UPDATE", [id, wid]);
    if (!old) fail("الفاتورة غير موجودة");
    if (await saleHasReturns(c, id)) fail("على هذه الفاتورة مرتجعات — ألغِ المرتجعات أولاً ثم عدّل");
    const method = normalizePaymentMethod(d.payment_method);
    const isCredit = method === PAY_CREDIT;
    let customer = str(d.customer);
    if (!customer) {
      if (isCredit) fail("اسم العميل مطلوب للبيع الآجل");
      customer = "عميل نقدي";
    }
    const lines = await buildSaleLines(c, wid, d.items);
    const total = r2(lines.reduce((s, l) => s + l.total, 0));
    const discount = r2(Math.max(0, num(d.discount)));
    if (discount > total) fail("الخصم أكبر من قيمة الفاتورة");
    const net = r2(total - discount);
    const profit = r2(lines.reduce((s, l) => s + l.profit, 0) - discount);

    // فرق الكميات لكل منتج
    const delta = new Map<number, number>();
    for (const it of await rows(c, "SELECT product_id, quantity FROM sale_items WHERE sale_id=$1", [id])) {
      if (it.product_id) delta.set(it.product_id, (delta.get(it.product_id) || 0) - num(it.quantity));
    }
    for (const l of lines) if (l.product_id) delta.set(l.product_id, (delta.get(l.product_id) || 0) + l.quantity);
    for (const [pid, q] of delta) if (Math.abs(q) < 1e-9) delta.delete(pid);
    await stockById(c, wid, delta, "sub");

    await c.query(`UPDATE sales SET customer=$1, phone=$2, date=$3, total=$4, discount=$5, remaining=$6,
      profit=$7, payment_method=$8, status=$9, notes=$10 WHERE id=$11 AND warehouse_id=$12`,
      [customer, str(d.phone), str(d.date) || old.date, total, discount, isCredit ? net : 0, profit,
       method, isCredit ? STATUS_PENDING : STATUS_PAID, str(d.notes), id, wid]);
    await c.query("DELETE FROM sale_items WHERE sale_id=$1", [id]);
    await insertSaleItems(c, id, lines);

    for (const cu of new Set([old.customer, customer])) if (cu) await reallocatePayments(c, wid, cu);
    return true;
  });
}

/** حذف فاتورة مع إرجاع الكميات للمخزون (delete_sale). */
export async function deleteSale(wid: number, id: number, restock = true) {
  return tx(async (c) => {
    const s = await one(c, "SELECT customer FROM sales WHERE id=$1 AND warehouse_id=$2", [id, wid]);
    if (!s) return false;
    if (await saleHasReturns(c, id)) fail("على هذه الفاتورة مرتجعات — ألغِ المرتجعات أولاً ثم احذف");
    if (restock) {
      const items = await rows(c, "SELECT product_id, code, quantity FROM sale_items WHERE sale_id=$1", [id]);
      const byId = new Map<number, number>(), byCode = new Map<string, number>();
      for (const it of items) {
        const q = num(it.quantity);
        if (!q) continue;
        if (it.product_id) addTo(byId, it.product_id, q);
        else if (it.code) addTo(byCode, it.code, q);
      }
      await stockById(c, wid, byId, "add");
      await stockByCode(c, wid, byCode, "add", false);
    }
    await c.query("DELETE FROM sales WHERE id=$1 AND warehouse_id=$2", [id, wid]);
    if (s.customer) {
      const left = await scalar(c, "SELECT COUNT(*) FROM sales WHERE warehouse_id=$1 AND customer=$2", [wid, s.customer]);
      if (left === 0) {
        await c.query("DELETE FROM customer_payments WHERE warehouse_id=$1 AND customer=$2", [wid, s.customer]);
      } else {
        await reallocatePayments(c, wid, s.customer);
      }
    }
    return true;
  });
}

// ──────────────────────────────────────────────
//  العملاء والمديونيات
// ──────────────────────────────────────────────
export async function getCustomersSummary(wid: number, search = "") {
  {
    const p: unknown[] = [wid];
    let extra = "";
    if (str(search)) {
      p.push(`%${str(search)}%`);
      extra = ` AND (customer ILIKE $2 OR phone ILIKE $2)`;
    }
    const [list, stats] = await Promise.all([q(`
      SELECT ss.customer, ss.phone, ss.invoices_count, ss.total_purchases, ss.last_invoice,
             ss.total_credit, ss.direct_paid,
             COALESCE(mp.total_manual,0) AS manual_paid,
             ss.direct_paid + COALESCE(mp.total_manual,0) AS total_paid,
             ss.total_credit - COALESCE(mp.total_manual,0) AS net_debt
      FROM (
        SELECT customer, MAX(phone) AS phone, COUNT(*) AS invoices_count, SUM(total) AS total_purchases,
               MAX(date) AS last_invoice,
               SUM(CASE WHEN ${IS_CREDIT} THEN (total-COALESCE(discount,0)) ELSE 0 END) AS total_credit,
               SUM(CASE WHEN payment_method NOT IN ('آجل','اجل') THEN (total-COALESCE(discount,0)) ELSE 0 END) AS direct_paid
        FROM sales WHERE warehouse_id=$1 AND customer IS NOT NULL AND customer<>''${extra}
        GROUP BY customer
      ) ss
      LEFT JOIN (
        SELECT customer, SUM(amount) AS total_manual FROM customer_payments
        WHERE warehouse_id=$1 AND ${REAL_PAYMENT} GROUP BY customer
      ) mp ON mp.customer = ss.customer
      ORDER BY (ss.total_credit - COALESCE(mp.total_manual,0)) DESC, ss.total_purchases DESC`, p),
      q(`SELECT COUNT(DISTINCT customer) AS total_customers,
        COUNT(DISTINCT CASE WHEN ${IS_CREDIT} AND remaining>0 THEN customer END) AS debtors_count,
        COALESCE(SUM(CASE WHEN ${IS_CREDIT} THEN remaining ELSE 0 END),0) AS total_debt
      FROM sales WHERE warehouse_id=$1 AND customer IS NOT NULL AND customer<>''`, [wid]).then((r) => r[0]),
    ]);
    for (const r of list) {
      r.invoices_count = num(r.invoices_count);
      for (const k of ["total_purchases", "total_credit", "direct_paid", "manual_paid", "total_paid", "net_debt"]) r[k] = r2(num(r[k]));
    }
    const totalDebt = num(stats.total_debt), debtors = num(stats.debtors_count);
    return {
      rows: list,
      stats: {
        total_customers: num(stats.total_customers), debtors_count: debtors,
        total_debt: r2(totalDebt), avg_debt: debtors ? r2(totalDebt / debtors) : 0,
      },
    };
  }
}

/** سجل مشتريات العميل صنفاً صنفاً (الحالية + المؤرشفة) مع رصيده الحالي. */
export async function getCustomerHistory(wid: number, customer: string, excludeSale = 0) {
  customer = str(customer);
  if (!customer) return null;
  return read(async (c) => {
    const items = await rows(c, `
      SELECT s.date, s.invoice_no, si.name, si.quantity, si.price, si.total, s.id AS sale_id, COALESCE(NULLIF(si.unit,''), p.unit, '') AS unit
        FROM sale_items si JOIN sales s ON s.id = si.sale_id LEFT JOIN products p ON p.id = si.product_id
       WHERE s.warehouse_id=$1 AND s.customer=$2 AND s.id<>$3
      UNION ALL
      SELECT a.date, a.invoice_no, x->>'name', NULLIF(x->>'quantity','')::float8,
             NULLIF(x->>'price','')::float8, NULLIF(x->>'total','')::float8, 0, COALESCE(x->>'unit','')
        FROM sales_archive a
        CROSS JOIN LATERAL jsonb_array_elements(
          CASE WHEN a.items ~ '^\\s*\\[' THEN a.items::jsonb ELSE '[]'::jsonb END) x
       WHERE a.warehouse_id=$1 AND a.customer=$2
      ORDER BY 1 DESC, 2 DESC LIMIT 300`, [wid, customer, excludeSale]);
    const inv = await one(c, `SELECT COUNT(*) AS cnt, COALESCE(SUM(total - COALESCE(discount,0)),0) AS amount
      FROM (SELECT total, discount FROM sales WHERE warehouse_id=$1 AND customer=$2 AND id<>$3
            UNION ALL SELECT total, discount FROM sales_archive WHERE warehouse_id=$1 AND customer=$2) t`,
      [wid, customer, excludeSale]);
    const led = await customerLedger(c, wid, customer);
    const phone = (await one(c, `SELECT phone FROM sales WHERE warehouse_id=$1 AND customer=$2 AND phone<>''
      ORDER BY id DESC LIMIT 1`, [wid, customer]))?.phone || "";
    return {
      customer, phone, invoices_count: num(inv.cnt), total: r2(num(inv.amount)),
      net_debt: led.netDebt,
      items: items.map((i) => ({ ...i, quantity: num(i.quantity), price: num(i.price), total: num(i.total) })),
    };
  });
}

export async function getCustomerDetail(wid: number, customer: string) {
  return read(async (c) => {
    const invoices = await rows(c, `SELECT id, invoice_no, date, total, discount, remaining, payment_method, status, phone
      FROM sales WHERE warehouse_id=$1 AND customer=$2 ORDER BY date DESC, id DESC`, [wid, customer]);
    if (invoices.length) {
      const names = await rows(c, `SELECT sale_id, STRING_AGG(name, '، ') AS product_name FROM sale_items
        WHERE sale_id = ANY($1::int[]) GROUP BY sale_id`, [invoices.map((i) => i.id)]);
      const m = new Map(names.map((n) => [n.sale_id, n.product_name]));
      for (const i of invoices) i.product_name = m.get(i.id) || "";
    }
    const payments = await rows(c, `SELECT id, amount, COALESCE(payment_type,'مدفوع كاش') AS payment_type, note, date
      FROM customer_payments WHERE warehouse_id=$1 AND customer=$2 AND ${REAL_PAYMENT}
      ORDER BY date DESC, id DESC`, [wid, customer]);
    const led = await customerLedger(c, wid, customer);
    return {
      customer, phone: invoices.find((i) => i.phone)?.phone || "",
      invoices, payments,
      total_ajal: r2(led.totalAjal), total_payments: r2(led.totalPaid),
      net_debt: led.netDebt, credit_balance: Math.max(0, -led.netDebt),
    };
  });
}

export async function addCustomerPayment(wid: number, d: any) {
  const customer = str(d.customer);
  const amount = r2(num(d.amount));
  if (!customer) fail("اسم العميل مطلوب");
  if (amount <= 0) fail("قيمة الدفعة يجب أن تكون أكبر من صفر");
  let ptype = normalizePaymentMethod(d.payment_type);
  if (ptype === PAY_CREDIT) ptype = PAY_CASH;
  return tx(async (c) => {
    const r = await one(c, `INSERT INTO customer_payments (warehouse_id, customer, phone, amount, payment_type, note, date)
      VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING id`,
      [wid, customer, str(d.phone), amount, ptype, str(d.note), str(d.date) || today()]);
    await reallocatePayments(c, wid, customer);
    return r.id;
  });
}

export async function deleteCustomerPayment(wid: number, id: number) {
  return tx(async (c) => {
    const p = await one(c, "SELECT customer FROM customer_payments WHERE id=$1 AND warehouse_id=$2", [id, wid]);
    if (!p) return false;
    await c.query("DELETE FROM customer_payments WHERE id=$1", [id]);
    await reallocatePayments(c, wid, p.customer);
    return true;
  });
}

export async function renameCustomer(wid: number, oldName: string, newName: string, phone?: string) {
  oldName = str(oldName); newName = str(newName);
  if (!oldName || !newName) fail("الاسم مطلوب");
  return tx(async (c) => {
    if (oldName !== newName) {
      for (const t of ["sales", "customer_payments", "sale_returns", "sales_archive"]) {
        await c.query(`UPDATE ${t} SET customer=$1 WHERE warehouse_id=$2 AND customer=$3`, [newName, wid, oldName]);
      }
      await reallocatePayments(c, wid, newName);
    }
    if (str(phone)) {
      await c.query("UPDATE sales SET phone=$1 WHERE warehouse_id=$2 AND customer=$3", [str(phone), wid, newName]);
      await c.query("UPDATE customer_payments SET phone=$1 WHERE warehouse_id=$2 AND customer=$3", [str(phone), wid, newName]);
    }
  });
}

export const getCustomerNames = (wid: number) =>
  read(async (c) => rows(c, `SELECT customer, MAX(phone) AS phone FROM sales WHERE warehouse_id=$1
    AND customer IS NOT NULL AND customer<>'' GROUP BY customer ORDER BY customer`, [wid]));

export async function purgeAutoPayments(wid: number) {
  return tx(async (c) => {
    const a = await c.query(`DELETE FROM customer_payments WHERE warehouse_id=$1 AND note LIKE 'دفعة تلقائية%'`, [wid]);
    const b = await c.query(`DELETE FROM customer_payments WHERE warehouse_id=$1 AND note LIKE 'سداد فاتورة%'`, [wid]);
    const cs = await rows(c, `SELECT DISTINCT customer FROM sales WHERE warehouse_id=$1 AND customer IS NOT NULL AND customer<>''`, [wid]);
    for (const r of cs) await reallocatePayments(c, wid, r.customer);
    return (a.rowCount || 0) + (b.rowCount || 0);
  });
}

// ──────────────────────────────────────────────
//  الأرشفة
// ──────────────────────────────────────────────
export async function archivePaidSales(wid: number, label: string) {
  label = str(label);
  if (!label) fail("اسم الأرشيف مطلوب");
  return tx(async (c) => {
    const list = await rows(c, `SELECT * FROM sales WHERE warehouse_id=$1
      AND (payment_method IS NULL OR payment_method NOT IN ('آجل','اجل') OR COALESCE(remaining,0) <= 0)
      AND NOT EXISTS (SELECT 1 FROM sale_returns r WHERE r.sale_id = sales.id)`, [wid]);
    if (!list.length) return 0;
    const ids = list.map((s) => s.id);
    const items = await saleItemsMap(c, ids);
    await insertMany(c, "sales_archive",
      ["archive_label", "warehouse_id", "invoice_no", "customer", "phone", "date", "total", "discount",
       "remaining", "profit", "payment_method", "status", "items"],
      ["text", "int", "text", "text", "text", "text", "float8", "float8", "float8", "float8", "text", "text", "text"],
      list.map((s) => [label, s.warehouse_id, s.invoice_no, s.customer, s.phone, s.date, s.total, s.discount,
        s.remaining, s.profit, s.payment_method, s.status,
        JSON.stringify((items.get(s.id) || []).map((r) => ({
          id: r.id, code: r.code, name: r.name, unit: r.unit, price: r.price, cost: r.cost,
          quantity: r.quantity, total: r.total, profit: r.profit })))]));
    const settled = new Map<string, number>();
    for (const s of list) {
      if (["آجل", "اجل"].includes(str(s.payment_method)) && s.customer) {
        const net = num(s.total) - num(s.discount);
        if (net > 0) settled.set(s.customer, (settled.get(s.customer) || 0) + net);
      }
    }
    for (const [cu, amt] of settled) await consumeCustomerPayments(c, wid, cu, amt);
    await c.query("DELETE FROM sales WHERE warehouse_id=$1 AND id = ANY($2::int[])", [wid, ids]);
    return list.length;
  });
}

export async function getArchiveLabels(wid: number) {
  return read(async (c) => (await rows(c, `SELECT archive_label, COUNT(*) AS count, MIN(date) AS from_date,
      MAX(date) AS to_date, COALESCE(SUM(total - COALESCE(discount,0)),0) AS amount, COALESCE(SUM(profit),0) AS profit
    FROM sales_archive WHERE warehouse_id=$1 GROUP BY archive_label ORDER BY MAX(archived_at) DESC`, [wid]))
    .map((r) => ({ ...r, count: num(r.count), amount: num(r.amount), profit: num(r.profit) })));
}

export async function getArchivedSales(wid: number, label: string) {
  return read(async (c) => (await rows(c, `SELECT * FROM sales_archive WHERE warehouse_id=$1 AND archive_label=$2
    ORDER BY date DESC, id DESC`, [wid, label])).map((r) => {
    let items: any[] = [];
    try { items = r.items ? JSON.parse(r.items) : []; } catch { items = []; }
    return { ...r, items };
  }));
}

export const deleteArchive = (wid: number, label: string) =>
  tx((c) => c.query("DELETE FROM sales_archive WHERE warehouse_id=$1 AND archive_label=$2", [wid, label]));

export const deleteArchivedSale = (wid: number, id: number) =>
  tx(async (c) => (await c.query("DELETE FROM sales_archive WHERE id=$1 AND warehouse_id=$2", [id, wid])).rowCount);

export const deleteArchivedPaid = (wid: number, label: string) =>
  tx(async (c) => (await c.query(`DELETE FROM sales_archive WHERE warehouse_id=$1 AND archive_label=$2
    AND (payment_method IS NULL OR payment_method NOT IN ('آجل','اجل')) AND COALESCE(remaining,0) <= 0`, [wid, label])).rowCount);

// ──────────────────────────────────────────────
//  المصاريف
// ──────────────────────────────────────────────
/** تصنيفات المصاريف الافتراضية (تظهر في القائمة المنسدلة دائماً). */
export const EXPENSE_CATEGORIES = [
  "رواتب", "إيجار", "كهرباء", "ماء", "نقل وشحن", "وقود", "صيانة", "اتصالات وإنترنت",
  "ضيافة", "مستلزمات مكتبية", "تسويق وإعلان", "رسوم حكومية", "عمولات", "أخرى",
];

export async function getExpenses(wid: number, o: any = {}) {
  {
    const p: unknown[] = [wid];
    let where = "warehouse_id=$1";
    if (o.date_from && o.date_to) { p.push(o.date_from, o.date_to); where += " AND date BETWEEN $2 AND $3"; }
    if (str(o.search)) { p.push(`%${str(o.search)}%`); where += ` AND (description ILIKE $${p.length} OR category ILIKE $${p.length} OR notes ILIKE $${p.length})`; }
    if (str(o.category)) { p.push(str(o.category)); where += ` AND COALESCE(NULLIF(category,''),'أخرى') = $${p.length}`; }
    // القائمة + كل التصنيفات المستخدمة في هذا المستودع (معاً)
    const [list, usedRows] = await Promise.all([
      q(`SELECT * FROM expenses WHERE ${where} ORDER BY date DESC, id DESC`, p),
      q(`SELECT DISTINCT category FROM expenses WHERE warehouse_id=$1 AND category IS NOT NULL AND category<>''`, [wid]),
    ]);
    const used = usedRows.map((r) => r.category as string);
    const cats = [...EXPENSE_CATEGORIES, ...used.filter((x) => !EXPENSE_CATEGORIES.includes(x)).sort()];
    const byCat = new Map<string, number>();
    for (const r of list) { const k = str(r.category) || "أخرى"; byCat.set(k, (byCat.get(k) || 0) + num(r.amount)); }
    return {
      rows: list, total: r2(list.reduce((s, r) => s + num(r.amount), 0)), categories: cats,
      by_category: [...byCat].map(([category, amount]) => ({ category, amount: r2(amount) })).sort((x, y) => y.amount - x.amount),
    };
  }
}

export async function saveExpense(wid: number, d: any) {
  const amount = r2(num(d.amount));
  if (amount <= 0) fail("المبلغ يجب أن يكون أكبر من صفر");
  if (!str(d.description)) fail("الوصف مطلوب");
  const vals = [str(d.description), str(d.category), amount, str(d.date) || today(), normalizePaymentMethod(d.payment_method), str(d.notes)];
  return tx(async (c) => {
    if (d.id) {
      await c.query(`UPDATE expenses SET description=$1, category=$2, amount=$3, date=$4, payment_method=$5, notes=$6
        WHERE id=$7 AND warehouse_id=$8`, [...vals, int(d.id), wid]);
      return int(d.id);
    }
    const r = await one(c, `INSERT INTO expenses (warehouse_id, description, category, amount, date, payment_method, notes)
      VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING id`, [wid, ...vals]);
    return r.id;
  });
}

export const deleteExpense = (wid: number, id: number) =>
  tx((c) => c.query("DELETE FROM expenses WHERE id=$1 AND warehouse_id=$2", [id, wid]));

// ──────────────────────────────────────────────
//  المشتريات والموردون
// ──────────────────────────────────────────────
async function reallocateSupplierPayments(c: Db, wid: number, supplier: string) {
  if (!supplier) return;
  const invs = await rows(c, `SELECT id, total, remaining,
      (SELECT COALESCE(SUM(amount),0) FROM supplier_payments WHERE warehouse_id=$1 AND supplier=$2) AS pool
    FROM purchases WHERE warehouse_id=$1 AND supplier=$2 ORDER BY date ASC, id ASC`, [wid, supplier]);
  if (!invs.length) return;
  let pool = num(invs[0].pool);
  const ids: number[] = [], rem: number[] = [];
  for (const inv of invs) {
    const total = num(inv.total);
    const applied = Math.min(pool, total);
    pool -= applied;
    const rest = r2(total - applied);
    if (inv.remaining === null || num(inv.remaining) !== rest) { ids.push(inv.id); rem.push(rest); }
  }
  if (ids.length) {
    await c.query(`UPDATE purchases p SET remaining = v.r
      FROM unnest($1::int[], $2::float8[]) AS v(id, r) WHERE p.id = v.id`, [ids, rem]);
  }
}

/** بنود المشتريات + زيادة المخزون وتحديث سعر الشراء — بأمرين فقط */
async function insertPurchaseLines(c: Db, wid: number, purchaseId: number, lines: any[]) {
  await insertMany(c, "purchase_items",
    ["purchase_id", "product_id", "product_name", "quantity", "price", "total"],
    ["int", "int", "text", "float8", "float8", "float8"],
    lines.map((l) => [purchaseId, l.product_id, l.product_name, l.quantity, l.price, l.total]));
  // الكمية مجمّعة لكل منتج، والسعر = آخر سعر موجب (نفس نتيجة التحديث صنفاً صنفاً)
  const qty = new Map<number, number>(), price = new Map<number, number>();
  for (const l of lines) {
    if (!l.product_id) continue;
    addTo(qty, l.product_id, l.quantity);
    if (l.price > 0) price.set(l.product_id, l.price);
  }
  const ids = [...qty.keys()];
  if (!ids.length) return;
  await c.query(`UPDATE products p SET quantity = p.quantity + v.q,
      price = CASE WHEN v.pr > 0 THEN v.pr ELSE p.price END, updated_at=${NOW_SQL}
    FROM unnest($1::int[], $2::float8[], $3::float8[]) AS v(id, q, pr) WHERE p.id = v.id AND p.warehouse_id = $4`,
    [ids, ids.map((k) => qty.get(k)), ids.map((k) => price.get(k) ?? 0), wid]);
}

/** إنقاص المخزون بكميات بنود فاتورة مشتريات (عند التعديل أو الحذف) */
async function unstockPurchase(c: Db, wid: number, id: number) {
  const m = new Map<number, number>();
  for (const it of await rows(c, "SELECT product_id, quantity FROM purchase_items WHERE purchase_id=$1", [id])) {
    if (it.product_id) addTo(m, it.product_id, num(it.quantity));
  }
  await stockById(c, wid, m, "sub0");
}

async function buildPurchaseLines(c: Db, wid: number, items: any[]) {
  const lines: any[] = [];
  const prods = await productsMap(c, wid, items, "id, name");
  for (const it of items || []) {
    const qty = num(it.quantity), price = num(it.price);
    if (qty <= 0) continue;
    let pid: number | null = null, name = str(it.product_name || it.name);
    if (it.product_id) {
      const p = prods.get(int(it.product_id));
      if (!p) fail("أحد المنتجات غير موجود في هذا المستودع");
      pid = p.id; name = p.name;
    }
    if (!name) fail("اسم الصنف مطلوب");
    lines.push({ product_id: pid, product_name: name, quantity: qty, price, total: r2(qty * price) });
  }
  if (!lines.length) fail("أضف صنفاً واحداً على الأقل");
  return lines;
}

export async function getPurchases(wid: number, o: any = {}) {
  const p: unknown[] = [wid];
  let where = "warehouse_id=$1";
  if (o.date_from && o.date_to) { p.push(o.date_from, o.date_to); where += " AND date BETWEEN $2 AND $3"; }
  if (str(o.search)) { p.push(`%${str(o.search)}%`); where += ` AND (supplier ILIKE $${p.length} OR invoice_no ILIKE $${p.length})`; }
  const [list, its, t] = await Promise.all([
    q(`SELECT * FROM purchases WHERE ${where} ORDER BY date DESC, id DESC`, p),
    q(`SELECT pi.*, COALESCE(p.unit,'') AS unit FROM purchase_items pi LEFT JOIN products p ON p.id = pi.product_id
      WHERE pi.purchase_id IN (SELECT id FROM purchases WHERE ${where}) ORDER BY pi.id`, p),
    q(`SELECT (SELECT COALESCE(SUM(total),0) FROM purchases WHERE warehouse_id=$1) AS total,
        (SELECT COALESCE(SUM(amount),0) FROM supplier_payments WHERE warehouse_id=$1) AS paid,
        (SELECT COUNT(*) FROM purchases WHERE warehouse_id=$1) AS cnt`, [wid]).then((r) => r[0]),
  ]);
  const m = groupBy(its, "purchase_id");
  for (const x of list) {
    x.total = num(x.total); x.remaining = num(x.remaining);
    x.paid = r2(x.total - x.remaining); x.items = m.get(x.id) || [];
  }
  const total = num(t.total), paid = num(t.paid);
  return {
    rows: list,
    totals: { count: num(t.cnt), total_purchases: r2(total), total_paid: r2(paid), total_remaining: r2(Math.max(0, total - paid)) },
  };
}

export async function addPurchase(wid: number, d: any) {
  const supplier = str(d.supplier);
  if (!supplier) fail("اسم المورد مطلوب");
  return tx(async (c) => {
    const lines = await buildPurchaseLines(c, wid, d.items);
    const total = r2(lines.reduce((s, l) => s + l.total, 0));
    const date = str(d.date) || today();
    const invoiceNo = await nextDocumentNo(c, "purchases", "PUR", wid);
    const p = await one(c, `INSERT INTO purchases (warehouse_id, invoice_no, supplier, date, total, notes, remaining)
      VALUES ($1,$2,$3,$4,$5,$6,$5) RETURNING id`, [wid, invoiceNo, supplier, date, total, str(d.notes)]);
    await insertPurchaseLines(c, wid, p.id, lines);
    const paidNow = r2(num(d.paid_now));
    if (paidNow > 0) {
      await c.query(`INSERT INTO supplier_payments (warehouse_id, supplier, amount, payment_type, note, date)
        VALUES ($1,$2,$3,$4,$5,$6)`, [wid, supplier, paidNow, normalizePaymentMethod(d.payment_type), `دفعة عند الشراء ${invoiceNo}`, date]);
    }
    await reallocateSupplierPayments(c, wid, supplier);
    return { id: p.id, invoice_no: invoiceNo };
  });
}

export async function updatePurchase(wid: number, id: number, d: any) {
  const supplier = str(d.supplier);
  if (!supplier) fail("اسم المورد مطلوب");
  return tx(async (c) => {
    const old = await one(c, "SELECT * FROM purchases WHERE id=$1 AND warehouse_id=$2 FOR UPDATE", [id, wid]);
    if (!old) fail("الفاتورة غير موجودة");
    await unstockPurchase(c, wid, id);
    const lines = await buildPurchaseLines(c, wid, d.items);
    const total = r2(lines.reduce((s, l) => s + l.total, 0));
    await c.query("UPDATE purchases SET supplier=$1, date=$2, total=$3, notes=$4, remaining=$3 WHERE id=$5",
      [supplier, str(d.date) || old.date, total, str(d.notes), id]);
    await c.query("DELETE FROM purchase_items WHERE purchase_id=$1", [id]);
    await insertPurchaseLines(c, wid, id, lines);
    for (const s of new Set([old.supplier, supplier])) await reallocateSupplierPayments(c, wid, s);
    return true;
  });
}

export async function getPurchase(wid: number, id: number) {
  return read(async (c) => {
    const p = await one(c, "SELECT * FROM purchases WHERE id=$1 AND warehouse_id=$2", [id, wid]);
    if (!p) return null;
    p.items = await rows(c, `SELECT pi.*, COALESCE(pr.unit,'') AS unit FROM purchase_items pi LEFT JOIN products pr ON pr.id = pi.product_id
      WHERE pi.purchase_id=$1 ORDER BY pi.id`, [id]);
    p.paid = r2(num(p.total) - num(p.remaining));
    return p;
  });
}

export async function deletePurchase(wid: number, id: number) {
  return tx(async (c) => {
    const p = await one(c, "SELECT supplier FROM purchases WHERE id=$1 AND warehouse_id=$2", [id, wid]);
    if (!p) return false;
    await unstockPurchase(c, wid, id);
    await c.query("DELETE FROM purchases WHERE id=$1", [id]);
    if (p.supplier) {
      const left = await scalar(c, "SELECT COUNT(*) FROM purchases WHERE warehouse_id=$1 AND supplier=$2", [wid, p.supplier]);
      if (left === 0) await c.query("DELETE FROM supplier_payments WHERE warehouse_id=$1 AND supplier=$2", [wid, p.supplier]);
      else await reallocateSupplierPayments(c, wid, p.supplier);
    }
    return true;
  });
}

export async function getSuppliersSummary(wid: number) {
  return read(async (c) => (await rows(c, `
    SELECT p.supplier, COUNT(*) AS purchases_count, COALESCE(SUM(p.total),0) AS total_purchases,
           MAX(p.date) AS last_purchase, COALESCE(sp.total_paid,0) AS total_paid,
           COALESCE(SUM(p.total),0) - COALESCE(sp.total_paid,0) AS net_debt
    FROM purchases p
    LEFT JOIN (SELECT supplier, SUM(amount) AS total_paid FROM supplier_payments WHERE warehouse_id=$1 GROUP BY supplier) sp
      ON sp.supplier = p.supplier
    WHERE p.warehouse_id=$1
    GROUP BY p.supplier, sp.total_paid
    ORDER BY net_debt DESC, p.supplier`, [wid])).map((r) => ({
      ...r, purchases_count: num(r.purchases_count), total_purchases: r2(num(r.total_purchases)),
      total_paid: r2(num(r.total_paid)), net_debt: r2(num(r.net_debt)),
    })));
}

export async function getSupplierDetail(wid: number, supplier: string) {
  return read(async (c) => {
    const tp = await scalar(c, "SELECT COALESCE(SUM(total),0) FROM purchases WHERE warehouse_id=$1 AND supplier=$2", [wid, supplier]);
    const pd = await scalar(c, "SELECT COALESCE(SUM(amount),0) FROM supplier_payments WHERE warehouse_id=$1 AND supplier=$2", [wid, supplier]);
    return {
      supplier, total_purchases: r2(tp), total_paid: r2(pd), net_debt: r2(tp - pd),
      purchases: await rows(c, `SELECT id, invoice_no, date, total, COALESCE(remaining,total) AS remaining, notes
        FROM purchases WHERE warehouse_id=$1 AND supplier=$2 ORDER BY date DESC, id DESC`, [wid, supplier]),
      payments: await rows(c, `SELECT * FROM supplier_payments WHERE warehouse_id=$1 AND supplier=$2
        ORDER BY date DESC, id DESC`, [wid, supplier]),
    };
  });
}

export async function addSupplierPayment(wid: number, d: any) {
  const amount = r2(num(d.amount));
  const supplier = str(d.supplier);
  if (!supplier) fail("اسم المورد مطلوب");
  if (amount <= 0) fail("قيمة الدفعة يجب أن تكون أكبر من صفر");
  return tx(async (c) => {
    const r = await one(c, `INSERT INTO supplier_payments (warehouse_id, supplier, amount, payment_type, note, date)
      VALUES ($1,$2,$3,$4,$5,$6) RETURNING id`,
      [wid, supplier, amount, normalizePaymentMethod(d.payment_type), str(d.note), str(d.date) || today()]);
    await reallocateSupplierPayments(c, wid, supplier);
    return r.id;
  });
}

export async function deleteSupplierPayment(wid: number, id: number) {
  return tx(async (c) => {
    const p = await one(c, "SELECT supplier FROM supplier_payments WHERE id=$1 AND warehouse_id=$2", [id, wid]);
    if (!p) return false;
    await c.query("DELETE FROM supplier_payments WHERE id=$1", [id]);
    await reallocateSupplierPayments(c, wid, p.supplier);
    return true;
  });
}

export const getKnownSuppliers = (wid: number) =>
  read(async (c) => (await rows(c, `SELECT supplier FROM purchases WHERE warehouse_id=$1 AND supplier IS NOT NULL AND supplier<>''
    UNION SELECT supplier FROM supplier_payments WHERE warehouse_id=$1 AND supplier IS NOT NULL AND supplier<>''
    ORDER BY supplier`, [wid])).map((r) => r.supplier));

// ──────────────────────────────────────────────
//  مرتجعات المبيعات
// ──────────────────────────────────────────────
function returnRatio(sale: any) {
  const total = num(sale.total), discount = num(sale.discount);
  if (total <= 0 || discount <= 0) return 1;
  return Math.max(0, (total - discount) / total);
}

async function returnableItems(c: Db, wid: number, saleId: number) {
  const list = await rows(c, `SELECT si.id AS sale_item_id, si.product_id, si.code, si.name, si.price, si.cost,
      si.quantity AS sold_qty,
      COALESCE((SELECT SUM(ri.quantity) FROM sale_return_items ri WHERE ri.sale_item_id = si.id),0) AS returned_qty
    FROM sale_items si JOIN sales s ON s.id = si.sale_id
    WHERE si.sale_id=$1 AND s.warehouse_id=$2 ORDER BY si.id`, [saleId, wid]);
  return list.map((d) => {
    const sold = num(d.sold_qty), ret = num(d.returned_qty);
    return { ...d, sold_qty: sold, returned_qty: ret, available_qty: Math.round(Math.max(0, sold - ret) * 1e4) / 1e4 };
  });
}

/** يبحث عن فاتورة برقمها أو معرّفها ويعيدها مع الأصناف القابلة للاسترجاع. */
export async function findSaleForReturn(wid: number, key: string) {
  return read(async (c) => {
    key = str(key);
    if (!key) fail("أدخل رقم الفاتورة");
    let sale = await one(c, "SELECT * FROM sales WHERE warehouse_id=$1 AND invoice_no=$2", [wid, key]);
    if (!sale && /^\d+$/.test(key)) {
      sale = await one(c, "SELECT * FROM sales WHERE warehouse_id=$1 AND (id=$2::int OR invoice_no=$3)",
        [wid, key, `INV${await docSuffix(c, wid)}-${key.padStart(6, "0")}`]);
    }
    if (!sale) fail("الفاتورة غير موجودة أو مؤرشفة — لا يمكن تسجيل مرتجع عليها");
    const items = await returnableItems(c, wid, sale.id);
    if (!items.length) fail("لا توجد أصناف مسجّلة في هذه الفاتورة");
    if (items.every((i) => i.available_qty <= 0.0001)) fail("كل أصناف هذه الفاتورة مُرتجعة بالكامل");
    return { sale, items, ratio: returnRatio(sale) };
  });
}

export async function addSaleReturn(wid: number, d: any) {
  return tx(async (c) => {
    const saleId = int(d.sale_id);
    const sale = await one(c, "SELECT * FROM sales WHERE id=$1 AND warehouse_id=$2 FOR UPDATE", [saleId, wid]);
    if (!sale) fail("الفاتورة غير موجودة أو مؤرشفة");
    const available = new Map((await returnableItems(c, wid, saleId)).map((i) => [i.sale_item_id, i]));
    const ratio = returnRatio(sale);
    const date = str(d.date) || today();
    const lines: any[] = [];
    let total = 0, profit = 0;
    for (const it of d.items || []) {
      const qty = Math.round(num(it.quantity) * 1e4) / 1e4;
      if (qty <= 0) continue;
      const src = available.get(int(it.sale_item_id));
      if (!src) fail("أحد الأصناف لا ينتمي لهذه الفاتورة");
      if (qty > src.available_qty + 0.0001) fail(`كمية استرجاع «${src.name || ""}» أكبر من المتاح (${src.available_qty})`);
      const price = num(src.price), cost = num(src.cost);
      const lt = r2(qty * price * ratio), lp = r2(qty * (price - cost) * ratio);
      total += lt; profit += lp;
      lines.push({ sale_item_id: src.sale_item_id, product_id: src.product_id, code: src.code || "", name: src.name || "",
        price, cost, quantity: qty, total: lt, profit: lp, restock: it.restock !== false });
    }
    if (!lines.length) fail("حدد كمية استرجاع لصنف واحد على الأقل");
    total = r2(total); profit = r2(profit);
    const returnNo = await nextDocumentNo(c, "returns", "RET", wid);
    const r = await one(c, `INSERT INTO sale_returns (warehouse_id, sale_id, return_no, invoice_no, customer, phone,
      date, total, profit, reason, refund_method, notes) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12) RETURNING id`,
      [wid, saleId, returnNo, sale.invoice_no || "", sale.customer || "", sale.phone || "", date, total, profit,
       str(d.reason), normalizePaymentMethod(d.refund_method), str(d.notes)]);
    await insertMany(c, "sale_return_items",
      ["return_id", "sale_item_id", "product_id", "code", "name", "price", "cost", "quantity", "total", "profit", "restock"],
      ["int", "int", "int", "text", "text", "float8", "float8", "float8", "float8", "float8", "bool"],
      lines.map((l) => [r.id, l.sale_item_id, l.product_id, l.code, l.name, l.price, l.cost, l.quantity, l.total, l.profit, l.restock]));
    const byId = new Map<number, number>(), byCode = new Map<string, number>();
    for (const l of lines) {
      if (!l.restock) continue;
      if (l.product_id) addTo(byId, l.product_id, l.quantity);
      else if (l.code) addTo(byCode, l.code, l.quantity);
    }
    await stockById(c, wid, byId, "add");
    await stockByCode(c, wid, byCode, "add");
    let creditNote = "";
    const customer = str(sale.customer);
    if (customer && ["آجل", "اجل"].includes(str(sale.payment_method)) && total > 0) {
      await c.query(`INSERT INTO customer_payments (warehouse_id, customer, phone, amount, payment_type, note, date)
        VALUES ($1,$2,$3,$4,$5,$6,$7)`, [wid, customer, sale.phone || "", total, PAY_RETURN, `مرتجع ${returnNo}`, date]);
      await c.query("UPDATE sale_returns SET credit_applied=$1 WHERE id=$2", [total, r.id]);
      await reallocatePayments(c, wid, customer);
      creditNote = `خُصمت ${total.toLocaleString("en-US", { minimumFractionDigits: 2 })} من مديونية العميل`;
    }
    return { return_id: r.id, return_no: returnNo, total, profit, items_count: lines.length, credit_note: creditNote };
  });
}

export async function getSaleReturns(wid: number, o: any = {}) {
  const p: unknown[] = [wid];
  let where = "warehouse_id=$1";
  if (o.date_from && o.date_to) { p.push(o.date_from, o.date_to); where += " AND date BETWEEN $2 AND $3"; }
  if (str(o.search)) { p.push(`%${str(o.search)}%`); where += ` AND (customer ILIKE $${p.length} OR invoice_no ILIKE $${p.length} OR return_no ILIKE $${p.length})`; }
  const [list, its] = await Promise.all([
    q(`SELECT * FROM sale_returns WHERE ${where} ORDER BY date DESC, id DESC`, p),
    q(`SELECT ri.*, COALESCE(NULLIF(si.unit,''), p.unit, '') AS unit FROM sale_return_items ri
      LEFT JOIN sale_items si ON si.id = ri.sale_item_id LEFT JOIN products p ON p.id = ri.product_id
      WHERE ri.return_id IN (SELECT id FROM sale_returns WHERE ${where}) ORDER BY ri.id`, p),
  ]);
  const m = groupBy(its, "return_id");
  for (const r of list) r.items = m.get(r.id) || [];
  return list;
}

export async function deleteSaleReturn(wid: number, id: number) {
  return tx(async (c) => {
    const ret = await one(c, "SELECT * FROM sale_returns WHERE id=$1 AND warehouse_id=$2", [id, wid]);
    if (!ret) return false;
    const byId = new Map<number, number>(), byCode = new Map<string, number>();
    for (const it of await rows(c, "SELECT * FROM sale_return_items WHERE return_id=$1", [id])) {
      if (!it.restock) continue;
      const q = num(it.quantity);
      if (it.product_id) addTo(byId, it.product_id, q);
      else if (it.code) addTo(byCode, it.code, q);
    }
    await stockById(c, wid, byId, "sub0");
    await stockByCode(c, wid, byCode, "sub0");
    await c.query("DELETE FROM customer_payments WHERE warehouse_id=$1 AND note=$2", [wid, `مرتجع ${ret.return_no || ""}`]);
    await c.query("DELETE FROM sale_returns WHERE id=$1", [id]);
    if (ret.customer) await reallocatePayments(c, wid, ret.customer);
    return true;
  });
}

// ──────────────────────────────────────────────
//  التقارير ولوحة التحكم
// ──────────────────────────────────────────────
// المبيعات الحالية + المؤرشفة: الأرشفة الشهرية لا تمحو التاريخ من التقارير
const ALL_SALES = `(SELECT warehouse_id, date, total, discount, profit, payment_method FROM sales
  UNION ALL SELECT warehouse_id, date, total, discount, profit, payment_method FROM sales_archive)`;
const ALL_ITEMS = `(SELECT s.warehouse_id, s.date, si.name, si.quantity, si.total, si.profit, COALESCE(NULLIF(si.unit,''), p.unit, '') AS unit
    FROM sale_items si JOIN sales s ON s.id = si.sale_id LEFT JOIN products p ON p.id = si.product_id
  UNION ALL
  SELECT a.warehouse_id, a.date, x->>'name', NULLIF(x->>'quantity','')::float8,
         NULLIF(x->>'total','')::float8, NULLIF(x->>'profit','')::float8, COALESCE(x->>'unit','')
    FROM sales_archive a
    CROSS JOIN LATERAL jsonb_array_elements(
      CASE WHEN a.items ~ '^\\s*\\[' THEN a.items::jsonb ELSE '[]'::jsonb END) x)`;
export async function getReport(wid: number, from: string, to: string) {
  if (!from || !to) fail("حدد الفترة");
  // استعلام واحد بدل 9 استعلامات متتالية (رحلة واحدة للقاعدة)
  const x = await read((c) => one(c, `SELECT
    (SELECT row_to_json(q) FROM (SELECT COUNT(*) AS cnt, COALESCE(SUM(total - COALESCE(discount,0)),0) AS amount,
      COALESCE(SUM(profit),0) AS profit, COALESCE(SUM(discount),0) AS discount
      FROM ${ALL_SALES} t WHERE warehouse_id=$1 AND date BETWEEN $2 AND $3) q) AS s,
    (SELECT row_to_json(q) FROM (SELECT COUNT(*) AS cnt, COALESCE(SUM(total),0) AS amount, COALESCE(SUM(profit),0) AS profit
      FROM sale_returns WHERE warehouse_id=$1 AND date BETWEEN $2 AND $3) q) AS r,
    (SELECT COALESCE(SUM(amount),0) FROM expenses WHERE warehouse_id=$1 AND date BETWEEN $2 AND $3) AS exp,
    (SELECT COALESCE(SUM(total),0) FROM purchases WHERE warehouse_id=$1 AND date BETWEEN $2 AND $3) AS pur,
    (SELECT COALESCE(SUM(amount),0) FROM customer_payments WHERE warehouse_id=$1
      AND date BETWEEN $2 AND $3 AND ${REAL_PAYMENT} AND COALESCE(payment_type,'') <> 'مرتجع') AS cust_pay,
    (SELECT COALESCE(json_agg(q ORDER BY q.amount DESC), '[]') FROM (SELECT payment_method, COUNT(*) AS cnt,
      COALESCE(SUM(total - COALESCE(discount,0)),0) AS amount
      FROM ${ALL_SALES} t WHERE warehouse_id=$1 AND date BETWEEN $2 AND $3 GROUP BY payment_method) q) AS by_method,
    (SELECT COALESCE(json_agg(q ORDER BY q.date), '[]') FROM (SELECT date, COALESCE(SUM(total - COALESCE(discount,0)),0) AS amount,
      COALESCE(SUM(profit),0) AS profit
      FROM ${ALL_SALES} t WHERE warehouse_id=$1 AND date BETWEEN $2 AND $3 GROUP BY date) q) AS daily,
    (SELECT COALESCE(json_agg(q ORDER BY q.amount DESC), '[]') FROM (SELECT name, MAX(unit) AS unit, COALESCE(SUM(quantity),0) AS qty,
      COALESCE(SUM(total),0) AS amount, COALESCE(SUM(profit),0) AS profit
      FROM ${ALL_ITEMS} t WHERE warehouse_id=$1 AND date BETWEEN $2 AND $3 GROUP BY name ORDER BY amount DESC LIMIT 20) q) AS top,
    (SELECT COALESCE(json_agg(q ORDER BY q.amount DESC), '[]') FROM (SELECT COALESCE(NULLIF(category,''),'بدون تصنيف') AS category,
      COALESCE(SUM(amount),0) AS amount
      FROM expenses WHERE warehouse_id=$1 AND date BETWEEN $2 AND $3 GROUP BY 1) q) AS exp_cats`, [wid, from, to]));
  const sx = x.s, rx = x.r;
  const sales = num(sx.amount), profit = num(sx.profit), retAmt = num(rx.amount), retProfit = num(rx.profit);
  const exp = num(x.exp);
  return {
    from, to,
    sales_count: num(sx.cnt), sales_total: r2(sales), sales_profit: r2(profit), discount: r2(num(sx.discount)),
    returns_count: num(rx.cnt), returns_total: r2(retAmt), returns_profit: r2(retProfit),
    net_sales: r2(sales - retAmt), net_profit: r2(profit - retProfit),
    expenses: r2(exp), purchases: r2(num(x.pur)), customer_payments: r2(num(x.cust_pay)),
    final_profit: r2(profit - retProfit - exp),
    by_method: (x.by_method as any[]).map((m) => ({ method: m.payment_method || PAY_CASH, count: num(m.cnt), amount: r2(num(m.amount)) })),
    daily: (x.daily as any[]).map((d) => ({ date: d.date, amount: r2(num(d.amount)), profit: r2(num(d.profit)) })),
    top_products: (x.top as any[]).map((t) => ({ name: t.name, unit: t.unit || "", qty: num(t.qty), amount: r2(num(t.amount)), profit: r2(num(t.profit)) })),
    expense_categories: (x.exp_cats as any[]).map((e) => ({ category: e.category, amount: r2(num(e.amount)) })),
  };
}

export async function getDashboard(wid: number) {
  const t = today();
  const monthStart = t.slice(0, 8) + "01";
  const from14 = addDays(t, -13);
  // استعلام واحد بدل 12 استعلاماً متتالياً
  const x = await read((c) => one(c, `SELECT
    (SELECT row_to_json(q) FROM (SELECT COUNT(*) AS cnt, COALESCE(SUM(quantity*price),0) AS stock_cost,
      COALESCE(SUM(quantity*sale_price),0) AS stock_sale,
      COUNT(*) FILTER (WHERE quantity <= COALESCE(min_stock,0)) AS low
      FROM products WHERE warehouse_id=$1) q) AS prod,
    (SELECT row_to_json(q) FROM (SELECT COUNT(*) AS cnt, COALESCE(SUM(total-COALESCE(discount,0)),0) AS amount, COALESCE(SUM(profit),0) AS profit
      FROM ${ALL_SALES} t WHERE warehouse_id=$1 AND date=$2) q) AS day,
    (SELECT row_to_json(q) FROM (SELECT COUNT(*) AS cnt, COALESCE(SUM(total-COALESCE(discount,0)),0) AS amount, COALESCE(SUM(profit),0) AS profit
      FROM ${ALL_SALES} t WHERE warehouse_id=$1 AND date BETWEEN $3 AND $2) q) AS month,
    (SELECT row_to_json(q) FROM (SELECT COALESCE(SUM(total),0) AS amount, COALESCE(SUM(profit),0) AS profit
      FROM sale_returns WHERE warehouse_id=$1 AND date BETWEEN $3 AND $2) q) AS month_ret,
    (SELECT COALESCE(SUM(amount),0) FROM expenses WHERE warehouse_id=$1 AND date BETWEEN $3 AND $2) AS month_exp,
    (SELECT COALESCE(SUM(remaining),0) FROM sales WHERE warehouse_id=$1 AND ${IS_CREDIT}) AS cust_debt,
    (SELECT COUNT(DISTINCT customer) FROM sales WHERE warehouse_id=$1 AND ${IS_CREDIT} AND remaining>0) AS debtors,
    (SELECT COALESCE(SUM(total),0) FROM purchases WHERE warehouse_id=$1) AS sup_total,
    (SELECT COALESCE(SUM(amount),0) FROM supplier_payments WHERE warehouse_id=$1) AS sup_paid,
    (SELECT COALESCE(json_agg(q), '[]') FROM (SELECT id, code, name, quantity, min_stock, unit FROM products
      WHERE warehouse_id=$1 AND quantity <= COALESCE(min_stock,0) ORDER BY quantity ASC, name LIMIT 8) q) AS low,
    (SELECT COALESCE(json_agg(q), '[]') FROM (SELECT id, invoice_no, customer, date, total, discount, payment_method, status, remaining
      FROM sales WHERE warehouse_id=$1 ORDER BY id DESC LIMIT 8) q) AS recent,
    (SELECT COALESCE(json_agg(q), '[]') FROM (SELECT date, COALESCE(SUM(total-COALESCE(discount,0)),0) AS amount
      FROM ${ALL_SALES} t WHERE warehouse_id=$1 AND date BETWEEN $4 AND $2 GROUP BY date) q) AS daily`,
    [wid, t, monthStart, from14]));
  const { prod, day, month } = x;
  const monthRet = x.month_ret;
  const monthExp = num(x.month_exp);
  const dm = new Map((x.daily as any[]).map((d) => [d.date, num(d.amount)]));
  const series: { date: string; amount: number }[] = [];
  for (let i = 0; i < 14; i++) {
    const k = addDays(from14, i);
    series.push({ date: k, amount: r2(dm.get(k) || 0) });
  }
  const mProfit = num(month.profit) - num(monthRet.profit);
  return {
    today: t,
    products_count: num(prod.cnt), stock_cost: r2(num(prod.stock_cost)), stock_sale: r2(num(prod.stock_sale)), low_count: num(prod.low),
    today_count: num(day.cnt), today_sales: r2(num(day.amount)), today_profit: r2(num(day.profit)),
    month_count: num(month.cnt), month_sales: r2(num(month.amount) - num(monthRet.amount)),
    month_profit: r2(mProfit), month_expenses: r2(monthExp), month_net: r2(mProfit - monthExp),
    customer_debt: r2(num(x.cust_debt)), debtors_count: num(x.debtors), supplier_debt: r2(Math.max(0, num(x.sup_total) - num(x.sup_paid))),
    low_stock: x.low, recent_sales: x.recent, series,
  };
}

export async function healthCheck(acc: Account) {
  return read(async (c) => {
    const L = await legacyTenantId(c);
    const users = await scalar(c, "SELECT COUNT(*) FROM users WHERE COALESCE(tenant_id,$1)=$2", [L, acc.tenant]);
    const whs = await scalar(c, "SELECT COUNT(*) FROM warehouses WHERE COALESCE(owner_id,$1)=$2", [L, acc.tenant]);
    const base = { account_id: acc.tenant, users_count: users, warehouses_count: whs };
    if (!acc.legacy) return base; // تفاصيل الخادم لصاحب النظام فقط
    const v = await one(c, "SELECT version() AS version, current_database() AS database, pg_size_pretty(pg_database_size(current_database())) AS size");
    return { ...base, ...v, server_time: new Date().toISOString() };
  });
}

// ──────────────────────────────────────────────
//  بيانات صفحة التقارير (مطابقة لـ ReportLoader في reports_page.py)
//  الخادم يجلب البيانات الخام للفترة، والصفحة تحسب التبويبات.
// ──────────────────────────────────────────────
export async function getReportData(acc: Account, scope: unknown, from: string, to: string) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(from) || !/^\d{4}-\d{2}-\d{2}$/.test(to)) fail("حدد الفترة");
  if (from > to) [from, to] = [to, from];
  {
    const L = await legacyId();
    const one_ = String(scope) === "ALL" ? null : int(scope);
    // مستودعات الحساب (أو المستودع المختار منها) — كاستعلام فرعي حتى تُرسل كل الاستعلامات معاً
    const W = `SELECT id FROM warehouses WHERE COALESCE(owner_id,$1)=$2 AND ($3::int IS NULL OR id=$3::int)`;
    const P = [L, acc.tenant, one_, from, to];
    const [whs, sales, items, arch, expRows, payRows, prodRows] = await Promise.all([
      q(`SELECT id, name FROM warehouses WHERE id IN (${W}) ORDER BY id`, [L, acc.tenant, one_]),
      // الفواتير الحالية + المؤرشفة
      q(`SELECT id, warehouse_id, invoice_no, customer, phone, date, total, discount,
          remaining, profit, payment_method, status, notes
        FROM sales WHERE warehouse_id IN (${W}) AND date BETWEEN $4 AND $5`, P),
      q(`SELECT si.sale_id, si.name, si.code, si.quantity, si.price, si.total,
          COALESCE(si.cost, p.price) AS cost, COALESCE(NULLIF(si.unit,''), p.unit, '') AS unit
        FROM sale_items si LEFT JOIN products p ON p.id = si.product_id
        WHERE si.sale_id IN (SELECT id FROM sales WHERE warehouse_id IN (${W}) AND date BETWEEN $4 AND $5)
        ORDER BY si.id`, P),
      q(`SELECT id, warehouse_id, invoice_no, customer, phone, date, total, discount,
          remaining, profit, payment_method, status, items
        FROM sales_archive WHERE warehouse_id IN (${W}) AND date BETWEEN $4 AND $5`, P),
      q(`SELECT id, warehouse_id, date, description, category, amount, payment_method, notes
        FROM expenses WHERE warehouse_id IN (${W}) AND date BETWEEN $4 AND $5 ORDER BY date DESC, id DESC`, P),
      // دفعات العملاء الحقيقية (بلا التلقائية ولا قيود المرتجع)
      q(`SELECT id, warehouse_id, customer, phone, amount, COALESCE(payment_type,'مدفوع كاش') AS payment_type, note, date
        FROM customer_payments WHERE warehouse_id IN (${W}) AND date BETWEEN $4 AND $5
          AND ${REAL_PAYMENT} AND COALESCE(payment_type,'') <> 'مرتجع' ORDER BY date DESC, id DESC`, P),
      // المخزون لقطة حالية لا تتأثر بالفترة
      q(`SELECT id, warehouse_id, code, name, unit, price, sale_price, quantity
        FROM products WHERE warehouse_id IN (${W}) ORDER BY name`, [L, acc.tenant, one_]),
    ]);
    if (one_ !== null && !whs.length) fail("لا تملك صلاحية على هذا المستودع");
    const ids = whs.map((w) => w.id);
    const wname = new Map(whs.map((w) => [w.id, w.name]));
    const byId = groupBy(items, "sale_id");

    const norm = (i: any) => ({
      name: i.name || "—", code: i.code || "", unit: i.unit || "",
      quantity: num(i.quantity), price: num(i.price),
      total: i.total === null || i.total === undefined ? num(i.price) * num(i.quantity) : num(i.total),
      cost: i.cost === null || i.cost === undefined || i.cost === "" ? null : num(i.cost),
    });
    const invoices = [
      ...sales.map((s) => ({ ...s, key: `s${s.id}`, archived: false, items: (byId.get(s.id) || []).map(norm) })),
      ...arch.map((s) => {
        let its: any[] = [];
        try { its = s.items ? JSON.parse(s.items) : []; } catch { its = []; }
        return { ...s, key: `a${s.id}`, archived: true, notes: "", items: (Array.isArray(its) ? its : []).map(norm) };
      }),
    ].map((s) => ({
      ...s, total: num(s.total), discount: num(s.discount), remaining: s.remaining === null ? null : num(s.remaining),
      profit: s.profit === null ? null : num(s.profit), warehouse: wname.get(s.warehouse_id) || "",
    }));

    const expenses = expRows
      .map((e) => ({ ...e, amount: num(e.amount), warehouse: wname.get(e.warehouse_id) || "" }));

    const payments = payRows
      .map((p) => ({ ...p, amount: num(p.amount) }));

    const products = prodRows
      .map((p) => ({ ...p, price: num(p.price), sale_price: num(p.sale_price), quantity: num(p.quantity), warehouse: wname.get(p.warehouse_id) || "" }));

    return { from, to, scope: String(scope) === "ALL" ? "ALL" : ids[0], warehouses: whs, invoices, expenses, payments, products,
      loaded_at: new Date().toISOString() };
  }
}

/** فواتير مستودع واحد أو كل مستودعات الحساب (مثل SalesLoader في sales_page.py). */
export async function getSalesScope(acc: Account, scope: unknown, limit = 2000) {
  limit = Math.max(1, Math.min(int(limit), 10_000));
  const L = await legacyId();
  const one_ = String(scope) === "ALL" ? null : int(scope);
  const W = `SELECT id FROM warehouses WHERE COALESCE(owner_id,$1)=$2 AND ($3::int IS NULL OR id=$3::int)`;
  const LIST = `SELECT id FROM sales WHERE warehouse_id IN (${W}) ORDER BY date DESC, id DESC LIMIT $4`;
  const P = [L, acc.tenant, one_, limit];
  const [whs, list, items] = await Promise.all([
    q(`SELECT id, name FROM warehouses WHERE id IN (${W}) ORDER BY id`, [L, acc.tenant, one_]),
    q(`SELECT * FROM sales WHERE warehouse_id IN (${W}) ORDER BY date DESC, id DESC LIMIT $4`, P),
    q(SALE_ITEMS_OF(LIST), P).then((r) => groupBy(r, "sale_id")),
  ]);
  if (one_ !== null && !whs.length) fail("لا تملك صلاحية على هذا المستودع");
  const names = new Map(whs.map((w) => [w.id, w.name]));
  for (const s of list) {
    s.items = items.get(s.id) || [];
    s.warehouse_name = names.get(s.warehouse_id) || "";
    for (const k of ["total", "discount", "remaining", "profit"]) s[k] = num(s[k]);
  }
  return { rows: list, scope: one_ === null ? "ALL" : whs[0].id, truncated: list.length >= limit };
}
