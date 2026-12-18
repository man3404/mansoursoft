// handler.ts — توجيه العمليات (نفس app/api/rpc و app/api/auth في نسخة الويب)
import { readSession, signSession } from "./auth.ts";
import * as R from "./repo.ts";
import * as B from "./billing.ts";
import { env } from "./db.ts";

type Ctx = { user: R.Account; wid: number; a: any };
type Handler = (ctx: Ctx) => Promise<unknown>;

const id = (v: unknown) => {
  const n = parseInt(String(v), 10);
  if (!Number.isFinite(n)) throw new Error("معرّف غير صالح");
  return n;
};
const adminOnly = (u: R.Account) => {
  if (u.role !== "admin") throw new Error("هذه العملية للمشرف فقط");
};
/** الحذف والتعديل الحساس يتطلّبان كلمة مرور صاحب الحساب (كما في نسخة سطح المكتب) */
const guarded = (fn: Handler): Handler => async (ctx) => {
  await R.requireActionPassword(ctx.a?.password, ctx.user);
  return fn(ctx);
};

const H: Record<string, Handler> = {
  me: async ({ user }) => user,
  dashboard: ({ wid }) => R.getDashboard(wid),
  report: ({ wid, a }) => R.getReport(wid, a.from, a.to),
  reportData: ({ user, a }) => R.getReportData(user, a.scope, String(a.from || ""), String(a.to || "")),

  // المستودعات
  warehouses: ({ user }) => R.getWarehouses(user),
  saveWarehouse: async ({ user, a }) => (adminOnly(user), R.saveWarehouse(user, a)),
  deleteWarehouse: guarded(async ({ user, a }) => (adminOnly(user), R.deleteWarehouse(user, id(a.id)))),

  // المنتجات
  products: ({ wid, a }) => R.getProducts(wid, a.search),
  categories: ({ wid }) => R.getCategories(wid),
  saveProduct: ({ wid, a }) => R.saveProduct(wid, a),
  deleteProduct: guarded(({ wid, a }) => R.deleteProduct(wid, id(a.id))),
  adjustStock: ({ wid, a }) => R.adjustStock(wid, id(a.id), a.delta),

  // المبيعات
  sales: ({ wid, a }) => R.getSalesFiltered(wid, a),
  salesScope: ({ user, a }) => R.getSalesScope(user, a.scope, Number(a.limit) || 2000),
  sale: ({ wid, a }) => R.getSale(wid, id(a.id)),
  createSale: ({ wid, a }) => R.createSale(wid, a),
  updateSale: guarded(({ wid, a }) => R.updateSale(wid, id(a.id), a)),
  deleteSale: guarded(({ wid, a }) => R.deleteSale(wid, id(a.id), a.restock !== false)),

  // العملاء
  customers: ({ wid, a }) => R.getCustomersSummary(wid, a.search),
  customerNames: ({ wid }) => R.getCustomerNames(wid),
  customerHistory: ({ wid, a }) => R.getCustomerHistory(wid, String(a.customer || ""), Number(a.exclude_sale) || 0),
  customer: ({ wid, a }) => R.getCustomerDetail(wid, String(a.customer || "")),
  addCustomerPayment: ({ wid, a }) => R.addCustomerPayment(wid, a),
  deleteCustomerPayment: guarded(({ wid, a }) => R.deleteCustomerPayment(wid, id(a.id))),
  renameCustomer: ({ wid, a }) => R.renameCustomer(wid, a.old_name, a.new_name, a.phone),

  // المشتريات والموردون
  purchases: ({ wid, a }) => R.getPurchases(wid, a),
  purchase: ({ wid, a }) => R.getPurchase(wid, id(a.id)),
  addPurchase: ({ wid, a }) => R.addPurchase(wid, a),
  updatePurchase: guarded(({ wid, a }) => R.updatePurchase(wid, id(a.id), a)),
  deletePurchase: guarded(({ wid, a }) => R.deletePurchase(wid, id(a.id))),
  suppliers: ({ wid }) => R.getSuppliersSummary(wid),
  supplierNames: ({ wid }) => R.getKnownSuppliers(wid),
  supplier: ({ wid, a }) => R.getSupplierDetail(wid, String(a.supplier || "")),
  addSupplierPayment: ({ wid, a }) => R.addSupplierPayment(wid, a),
  deleteSupplierPayment: guarded(({ wid, a }) => R.deleteSupplierPayment(wid, id(a.id))),

  // المصاريف
  expenses: ({ wid, a }) => R.getExpenses(wid, a),
  saveExpense: ({ wid, a }) => R.saveExpense(wid, a),
  deleteExpense: guarded(({ wid, a }) => R.deleteExpense(wid, id(a.id))),

  // المرتجعات
  returns: ({ wid, a }) => R.getSaleReturns(wid, a),
  findSaleForReturn: ({ wid, a }) => R.findSaleForReturn(wid, a.key),
  addReturn: ({ wid, a }) => R.addSaleReturn(wid, a),
  deleteReturn: guarded(({ wid, a }) => R.deleteSaleReturn(wid, id(a.id))),

  // الأرشيف
  archiveLabels: ({ wid }) => R.getArchiveLabels(wid),
  archived: ({ wid, a }) => R.getArchivedSales(wid, String(a.label || "")),
  archivePaid: guarded(({ wid, a }) => R.archivePaidSales(wid, a.label)),
  deleteArchive: guarded(({ wid, a }) => R.deleteArchive(wid, String(a.label || ""))),
  deleteArchivedSale: guarded(({ wid, a }) => R.deleteArchivedSale(wid, id(a.id))),
  deleteArchivedPaid: guarded(({ wid, a }) => R.deleteArchivedPaid(wid, String(a.label || ""))),

  // الإعدادات
  changePassword: ({ user, a }) => R.changePassword(user, String(a.old || ""), String(a.new || "")),
  users: async ({ user }) => (adminOnly(user), R.listUsers(user)),
  saveUser: async ({ user, a }) => (adminOnly(user), R.saveUser(user, a)),
  deleteUser: guarded(async ({ user, a }) => (adminOnly(user), R.deleteUser(user, id(a.id)))),
  health: ({ user }) => R.healthCheck(user),
  purgeAutoPayments: guarded(async ({ user, wid }) => (adminOnly(user), R.purgeAutoPayments(wid))),

  // الاشتراك
  mySubscription: ({ user }) => B.mySubscription(user),

  // لوحة صاحب المنصة
  ownerAccounts: ({ user }) => B.ownerAccounts(user),
  ownerExtend: ({ user, a }) => B.ownerExtend(user, a),
  ownerSetSub: ({ user, a }) => B.ownerSetSub(user, a),
  ownerPayments: ({ user, a }) => B.ownerPayments(user, a),
  ownerDeletePayment: guarded(({ user, a }) => B.ownerDeletePayment(user, a)),
  ownerSettings: ({ user }) => B.ownerGetSettings(user),
  ownerSaveSettings: ({ user, a }) => B.ownerSaveSettings(user, a),
};

/** العمليات المسموحة بعد انتهاء الاشتراك (عرض فقط) */
const READ_ONLY = new Set([
  "me", "dashboard", "report", "reportData", "warehouses", "products", "categories",
  "sales", "salesScope", "sale", "customers", "customerNames", "customerHistory", "customer",
  "purchases", "purchase", "suppliers", "supplierNames", "supplier", "expenses", "returns",
  "findSaleForReturn", "archiveLabels", "archived", "users", "health", "changePassword", "mySubscription",
]);

const NO_WAREHOUSE = new Set([
  "me", "warehouses", "saveWarehouse", "deleteWarehouse", "changePassword",
  "users", "saveUser", "deleteUser", "health", "reportData", "salesScope",
  "mySubscription", "ownerAccounts", "ownerExtend", "ownerSetSub", "ownerPayments",
  "ownerDeletePayment", "ownerSettings", "ownerSaveSettings",
]);

/** عمليات تغيّر المستخدمين أو المستودعات → تمسح ذاكرة الصلاحيات المؤقتة */
const AUTH_CHANGES = new Set(["saveWarehouse", "deleteWarehouse", "saveUser", "deleteUser", "changePassword"]);

// حدّ بسيط لعدد التسجيلات من نفس العنوان (يمنع إغراق القاعدة بحسابات وهمية)
const hits = new Map<string, number[]>();
function tooMany(key: string, limit: number, windowMs: number) {
  const now = Date.now();
  const list = (hits.get(key) || []).filter((t) => now - t < windowMs);
  list.push(now);
  hits.set(key, list);
  return list.length > limit;
}

/** يحوّل أي ناتج لقيمة JSON آمنة (BigInt → رقم) */
function plain(v: unknown): unknown {
  return JSON.parse(JSON.stringify(v ?? null, (_k, x) => (typeof x === "bigint" ? Number(x) : x)));
}

export async function handle(body: any, token: string, ip = "local"): Promise<Record<string, unknown>> {
  const fn = String(body?.fn || "");
  const a = body?.args || {};
  try {
    // ── الدخول وإنشاء الحساب ──
    if (fn === "login") {
      if (tooMany(`login:${ip}`, 20, 60_000)) return { error: "محاولات كثيرة — انتظر دقيقة" };
      const user = await R.login(String(a.username || "").trim(), String(a.password || ""));
      if (!user) return { error: "اسم المستخدم أو كلمة المرور غير صحيحة" };
      return { data: { user, token: await signSession(user) } };
    }
    if (fn === "signup") {
      if (/^(0|false|no)$/i.test(env("ALLOW_SIGNUP") || "")) return { error: "إنشاء الحسابات الجديدة متوقف حالياً" };
      if (tooMany(`signup:${ip}`, 5, 3600_000)) return { error: "محاولات كثيرة — حاول بعد ساعة" };
      const user = await R.signup(a);
      return { data: { user, token: await signSession(user) } };
    }

    // ── باقي العمليات تحتاج جلسة ──
    const session = await readSession(token);
    if (!session) return { error: "انتهت الجلسة — سجّل الدخول مجدداً", auth: true };
    const handler = Object.prototype.hasOwnProperty.call(H, fn) ? H[fn] : undefined;
    if (!handler) return { error: "عملية غير معروفة" };

    const user = await R.loadAccount(session.id);
    if (!user) return { error: "الحساب غير موجود — سجّل الدخول مجدداً", auth: true };
    let wid = 0;
    if (!NO_WAREHOUSE.has(fn)) {
      wid = parseInt(String(a.warehouse_id ?? ""), 10);
      if (!Number.isFinite(wid) || wid <= 0) throw new Error("اختر المستودع أولاً");
      await R.assertWarehouse(user, wid); // لا وصول لمستودعات حساب آخر
    }
    // ── الاشتراك: بعد الانتهاء يبقى العرض فقط، وحدود الخطة عند الإضافة ──
    if (!B.isPlatformTenant(user)) {
      const sub = await B.getSub(user.tenant);
      if (B.isExpired(sub) && !READ_ONLY.has(fn)) {
        return {
          error: `انتهى اشتراكك في ${sub.expires_at} — يمكنك العرض والطباعة فقط. جدّد من صفحة «اشتراكي»`,
          subscription: true,
        };
      }
      if (fn === "saveWarehouse" && !a.id) await B.checkLimit(user, "warehouse");
      if (fn === "saveUser" && !a.id) await B.checkLimit(user, "user");
    }
    const data = await handler({ user, wid, a });
    if (AUTH_CHANGES.has(fn)) R.invalidateAuthCache();
    return { data: plain(data) };
  } catch (e: any) {
    if (e?.code) console.error(`[api:${fn}]`, e);
    return { error: pgMessage(e) };
  }
}

function pgMessage(e: any): string {
  switch (e?.code) {
    case "23505":
      return "القيمة مكررة (رقم فاتورة أو اسم مستخدم موجود مسبقاً)";
    case "23503":
      return "لا يمكن الحذف: السجل مرتبط بسجلات أخرى";
    case "ECONNREFUSED":
    case "ENOTFOUND":
    case "ETIMEDOUT":
    case "CONNECT_TIMEOUT":
      return "تعذّر الاتصال بقاعدة البيانات — حاول بعد قليل";
    case "42P01":
      return "جداول البرنامج غير موجودة — شغّل ملف supabase/migrations في SQL Editor أولاً";
    default:
      return e?.message || "خطأ غير متوقع";
  }
}
