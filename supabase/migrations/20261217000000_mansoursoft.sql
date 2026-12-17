-- ═══════════════════════════════════════════════════════════════
--  MansourSoft — قاعدة البيانات على Supabase
--  آمن للتشغيل أكثر من مرة: لا يحذف شيئاً ولا يكرر البيانات.
--  إن كانت الجداول موجودة من نسخة الويب أو سطح المكتب تبقى كما هي.
--  شغّله مرة واحدة: Supabase ← SQL Editor ← الصق ← Run
--  (أو: supabase db push)
-- ═══════════════════════════════════════════════════════════════

SELECT pg_advisory_xact_lock(774411);

CREATE TABLE IF NOT EXISTS users (
  id SERIAL PRIMARY KEY, username TEXT UNIQUE NOT NULL, password TEXT NOT NULL,
  name TEXT, role TEXT DEFAULT 'user',
  created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'));

CREATE TABLE IF NOT EXISTS warehouses (
  id SERIAL PRIMARY KEY, name TEXT NOT NULL, location TEXT,
  created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'));

CREATE TABLE IF NOT EXISTS products (
  id SERIAL PRIMARY KEY,
  warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE CASCADE,
  code TEXT, name TEXT NOT NULL, category TEXT,
  price DOUBLE PRECISION DEFAULT 0, sale_price DOUBLE PRECISION DEFAULT 0,
  quantity DOUBLE PRECISION DEFAULT 0, min_stock DOUBLE PRECISION DEFAULT 0, unit TEXT,
  created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'),
  updated_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'));

CREATE TABLE IF NOT EXISTS sales (
  id SERIAL PRIMARY KEY,
  warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE CASCADE,
  invoice_no TEXT UNIQUE, customer TEXT, phone TEXT,
  date TEXT DEFAULT to_char(now(), 'YYYY-MM-DD'),
  total DOUBLE PRECISION DEFAULT 0, discount DOUBLE PRECISION DEFAULT 0,
  remaining DOUBLE PRECISION DEFAULT 0, profit DOUBLE PRECISION DEFAULT 0,
  payment_method TEXT DEFAULT 'مدفوع', status TEXT DEFAULT 'مدفوعة', notes TEXT DEFAULT '',
  created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'));

CREATE TABLE IF NOT EXISTS sale_items (
  id SERIAL PRIMARY KEY,
  sale_id INTEGER REFERENCES sales(id) ON DELETE CASCADE,
  product_id INTEGER REFERENCES products(id) ON DELETE SET NULL,
  code TEXT, name TEXT, price DOUBLE PRECISION, cost DOUBLE PRECISION,
  quantity DOUBLE PRECISION, total DOUBLE PRECISION, profit DOUBLE PRECISION);

CREATE TABLE IF NOT EXISTS expenses (
  id SERIAL PRIMARY KEY,
  warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE CASCADE,
  description TEXT, category TEXT, amount DOUBLE PRECISION DEFAULT 0,
  date TEXT DEFAULT to_char(now(), 'YYYY-MM-DD'),
  payment_method TEXT DEFAULT 'مدفوع', notes TEXT,
  created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'));

CREATE TABLE IF NOT EXISTS purchases (
  id SERIAL PRIMARY KEY,
  warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE CASCADE,
  invoice_no TEXT UNIQUE, supplier TEXT,
  date TEXT DEFAULT to_char(now(), 'YYYY-MM-DD'),
  total DOUBLE PRECISION DEFAULT 0, notes TEXT,
  created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'));

CREATE TABLE IF NOT EXISTS purchase_items (
  id SERIAL PRIMARY KEY,
  purchase_id INTEGER REFERENCES purchases(id) ON DELETE CASCADE,
  product_id INTEGER REFERENCES products(id) ON DELETE SET NULL,
  product_name TEXT, quantity DOUBLE PRECISION, price DOUBLE PRECISION, total DOUBLE PRECISION);

CREATE TABLE IF NOT EXISTS sales_archive (
  id SERIAL PRIMARY KEY, archive_label TEXT,
  warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE CASCADE,
  invoice_no TEXT, customer TEXT, phone TEXT, date TEXT,
  total DOUBLE PRECISION DEFAULT 0, discount DOUBLE PRECISION DEFAULT 0,
  remaining DOUBLE PRECISION DEFAULT 0, profit DOUBLE PRECISION DEFAULT 0,
  payment_method TEXT, status TEXT, items TEXT,
  archived_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'));

CREATE TABLE IF NOT EXISTS customer_payments (
  id SERIAL PRIMARY KEY,
  warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE CASCADE,
  customer TEXT NOT NULL, phone TEXT, amount DOUBLE PRECISION DEFAULT 0,
  payment_type TEXT DEFAULT 'مدفوع كاش', note TEXT,
  date TEXT DEFAULT to_char(now(), 'YYYY-MM-DD'),
  created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'));

CREATE TABLE IF NOT EXISTS supplier_payments (
  id SERIAL PRIMARY KEY,
  warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE CASCADE,
  supplier TEXT NOT NULL, amount DOUBLE PRECISION DEFAULT 0,
  payment_type TEXT DEFAULT 'مدفوع كاش', note TEXT,
  date TEXT DEFAULT to_char(now(), 'YYYY-MM-DD'),
  created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'));

CREATE TABLE IF NOT EXISTS sale_returns (
  id SERIAL PRIMARY KEY,
  warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE CASCADE,
  sale_id INTEGER REFERENCES sales(id) ON DELETE SET NULL,
  return_no TEXT UNIQUE, invoice_no TEXT, customer TEXT, phone TEXT,
  date TEXT DEFAULT to_char(now(), 'YYYY-MM-DD'),
  total DOUBLE PRECISION DEFAULT 0, profit DOUBLE PRECISION DEFAULT 0,
  credit_applied DOUBLE PRECISION DEFAULT 0,
  reason TEXT, refund_method TEXT, notes TEXT,
  created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'));

CREATE TABLE IF NOT EXISTS sale_return_items (
  id SERIAL PRIMARY KEY,
  return_id INTEGER REFERENCES sale_returns(id) ON DELETE CASCADE,
  sale_item_id INTEGER, product_id INTEGER, code TEXT, name TEXT,
  price DOUBLE PRECISION DEFAULT 0, cost DOUBLE PRECISION DEFAULT 0,
  quantity DOUBLE PRECISION DEFAULT 0, total DOUBLE PRECISION DEFAULT 0,
  profit DOUBLE PRECISION DEFAULT 0, restock BOOLEAN DEFAULT TRUE);

CREATE TABLE IF NOT EXISTS document_sequences (
  doc_type TEXT PRIMARY KEY, last_number INTEGER NOT NULL DEFAULT 0);

-- ── أعمدة أُضيفت لاحقاً ──
ALTER TABLE customer_payments ADD COLUMN IF NOT EXISTS payment_type TEXT DEFAULT 'مدفوع كاش';
ALTER TABLE products ADD COLUMN IF NOT EXISTS sale_price DOUBLE PRECISION DEFAULT 0;
ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS unit TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS tenant_id INTEGER;
ALTER TABLE warehouses ADD COLUMN IF NOT EXISTS owner_id INTEGER;
ALTER TABLE purchases ADD COLUMN IF NOT EXISTS remaining DOUBLE PRECISION DEFAULT 0;

-- ── الفهارس ──
CREATE INDEX IF NOT EXISTS idx_products_warehouse ON products(warehouse_id);
CREATE INDEX IF NOT EXISTS idx_products_name ON products(name);
CREATE INDEX IF NOT EXISTS idx_sales_warehouse ON sales(warehouse_id);
CREATE INDEX IF NOT EXISTS idx_sales_date ON sales(warehouse_id, date);
CREATE INDEX IF NOT EXISTS idx_sales_customer ON sales(customer);
CREATE INDEX IF NOT EXISTS idx_sales_status ON sales(status);
CREATE INDEX IF NOT EXISTS idx_sale_items_sale ON sale_items(sale_id);
CREATE INDEX IF NOT EXISTS idx_sale_items_product ON sale_items(product_id);
CREATE INDEX IF NOT EXISTS idx_expenses_warehouse ON expenses(warehouse_id);
CREATE INDEX IF NOT EXISTS idx_expenses_date ON expenses(warehouse_id, date);
CREATE INDEX IF NOT EXISTS idx_purchases_warehouse ON purchases(warehouse_id);
CREATE INDEX IF NOT EXISTS idx_purchases_date ON purchases(warehouse_id, date);
CREATE INDEX IF NOT EXISTS idx_purchase_items_purchase ON purchase_items(purchase_id);
CREATE INDEX IF NOT EXISTS idx_archive_warehouse ON sales_archive(warehouse_id);
CREATE INDEX IF NOT EXISTS idx_archive_label ON sales_archive(archive_label);
CREATE INDEX IF NOT EXISTS idx_customer_payments_warehouse ON customer_payments(warehouse_id);
CREATE INDEX IF NOT EXISTS idx_customer_payments_customer ON customer_payments(customer);
CREATE INDEX IF NOT EXISTS idx_products_warehouse_code ON products(warehouse_id, code);
CREATE INDEX IF NOT EXISTS idx_products_warehouse_name ON products(warehouse_id, name);
CREATE INDEX IF NOT EXISTS idx_sales_warehouse_customer_date ON sales(warehouse_id, customer, date DESC, id DESC);
CREATE INDEX IF NOT EXISTS idx_sales_warehouse_status_date ON sales(warehouse_id, status, date DESC, id DESC);
CREATE INDEX IF NOT EXISTS idx_sales_warehouse_invoice ON sales(warehouse_id, invoice_no);
CREATE INDEX IF NOT EXISTS idx_purchases_warehouse_supplier_date ON purchases(warehouse_id, supplier, date DESC, id DESC);
CREATE INDEX IF NOT EXISTS idx_archive_warehouse_label_date ON sales_archive(warehouse_id, archive_label, date DESC);
CREATE INDEX IF NOT EXISTS idx_customer_payments_warehouse_customer_date ON customer_payments(warehouse_id, customer, date DESC, id DESC);
CREATE INDEX IF NOT EXISTS idx_sales_warehouse_payment ON sales(warehouse_id, payment_method);
CREATE INDEX IF NOT EXISTS idx_sale_items_sale_product ON sale_items(sale_id, product_id);
CREATE INDEX IF NOT EXISTS idx_archive_warehouse_customer ON sales_archive(warehouse_id, customer);
CREATE INDEX IF NOT EXISTS idx_products_category ON products(warehouse_id, category);
CREATE INDEX IF NOT EXISTS idx_expenses_category ON expenses(warehouse_id, category);
CREATE INDEX IF NOT EXISTS idx_supplier_payments_warehouse ON supplier_payments(warehouse_id);
CREATE INDEX IF NOT EXISTS idx_supplier_payments_supplier ON supplier_payments(warehouse_id, supplier, date DESC, id DESC);
CREATE INDEX IF NOT EXISTS idx_returns_warehouse_date ON sale_returns(warehouse_id, date DESC, id DESC);
CREATE INDEX IF NOT EXISTS idx_returns_sale ON sale_returns(sale_id);
CREATE INDEX IF NOT EXISTS idx_returns_customer ON sale_returns(warehouse_id, customer);
CREATE INDEX IF NOT EXISTS idx_return_items_return ON sale_return_items(return_id);
CREATE INDEX IF NOT EXISTS idx_return_items_sale_item ON sale_return_items(sale_item_id);
CREATE INDEX IF NOT EXISTS idx_users_tenant ON users(tenant_id);
CREATE INDEX IF NOT EXISTS idx_warehouses_owner ON warehouses(owner_id);

-- ── تسلسلات الترقيم ──
INSERT INTO document_sequences (doc_type, last_number) VALUES ('sales', 0) ON CONFLICT (doc_type) DO NOTHING;
INSERT INTO document_sequences (doc_type, last_number) VALUES ('purchases', 0) ON CONFLICT (doc_type) DO NOTHING;
UPDATE document_sequences SET last_number = GREATEST(last_number, (
  SELECT COALESCE(MAX(NULLIF(regexp_replace(invoice_no, '\D', '', 'g'), '')::BIGINT), 0)
  FROM sales WHERE invoice_no LIKE 'INV-%')) WHERE doc_type = 'sales';
UPDATE document_sequences SET last_number = GREATEST(last_number, (
  SELECT COALESCE(MAX(NULLIF(regexp_replace(invoice_no, '\D', '', 'g'), '')::BIGINT), 0)
  FROM purchases WHERE invoice_no LIKE 'PUR-%')) WHERE doc_type = 'purchases';

-- ── تنظيف بيانات قديمة (نفس ترحيلات database.py) ──
UPDATE customer_payments SET payment_type='بنكي', note=TRIM(REPLACE(note,'[بنكي]','')) WHERE note LIKE '[بنكي]%';
UPDATE customer_payments SET payment_type='مدفوع كاش', note=TRIM(REPLACE(note,'[مدفوع كاش]','')) WHERE note LIKE '[مدفوع كاش]%';
UPDATE customer_payments SET payment_type='مدفوع كاش' WHERE payment_type IS NULL OR TRIM(payment_type)='';
UPDATE products SET sale_price = ROUND((COALESCE(price,0)*1.05)::numeric, 2) WHERE sale_price IS NULL OR sale_price <= 0;
UPDATE purchases SET remaining = total WHERE remaining IS NULL;
UPDATE sales SET payment_method='مدفوع كاش' WHERE payment_method IN ('مدفوع','كاش','نقدي');
UPDATE sales SET payment_method='آجل' WHERE payment_method='اجل';

-- ── الحماية: لا أحد يقرأ الجداول بمفتاح Supabase العام ──
-- التطبيق لا يلمس الجداول مباشرة؛ كل العمليات تمر عبر Edge Function «api»
-- التي تتصل بالقاعدة كمالك وتتحقق من الجلسة والصلاحيات.
DO $$ DECLARE t text; BEGIN
  FOR t IN SELECT unnest(ARRAY['users','warehouses','products','sales','sale_items','expenses','purchases',
    'purchase_items','sales_archive','customer_payments','supplier_payments','sale_returns',
    'sale_return_items','document_sequences'])
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON public.%I FROM anon, authenticated', t);
  END LOOP;
EXCEPTION WHEN undefined_object THEN
  -- قاعدة PostgreSQL عادية (ليست Supabase): لا توجد أدوار anon/authenticated
  NULL;
END $$;

-- ── البيانات الافتراضية ──
-- المشرف: admin / admin123  (غيّر كلمة المرور فور أول دخول من الإعدادات)
INSERT INTO users (username, password, name, role)
SELECT 'admin',
       'pbkdf2_sha256$310000$0e68be1c823cddcf2d9f863ecca32f79$a7b393e7167627c1fd5c05ceba60bc3844a905a344e715fa000109b5f13e41d9',
       'المشرف', 'admin'
WHERE NOT EXISTS (SELECT 1 FROM users WHERE username = 'admin');

INSERT INTO warehouses (name, location)
SELECT 'المستودع الرئيسي', '' WHERE NOT EXISTS (SELECT 1 FROM warehouses);
