-- الاشتراكات — اختياري: الدالة api تنشئ هذه الجداول تلقائياً عند أول طلب
CREATE TABLE IF NOT EXISTS subscriptions (
  tenant_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  plan TEXT NOT NULL DEFAULT 'trial',
  period TEXT NOT NULL DEFAULT 'trial',
  expires_at TEXT NOT NULL,
  notes TEXT DEFAULT '',
  created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'),
  updated_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'));

CREATE TABLE IF NOT EXISTS subscription_payments (
  id SERIAL PRIMARY KEY,
  tenant_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
  plan TEXT, period TEXT, months INTEGER DEFAULT 0,
  amount DOUBLE PRECISION DEFAULT 0,
  method TEXT, reference TEXT, note TEXT,
  old_expires TEXT, new_expires TEXT,
  created_by INTEGER,
  created_at TEXT DEFAULT to_char(now(), 'YYYY-MM-DD HH24:MI:SS'));

CREATE TABLE IF NOT EXISTS billing_settings (key TEXT PRIMARY KEY, value TEXT);
CREATE INDEX IF NOT EXISTS idx_sub_payments_tenant ON subscription_payments(tenant_id, id DESC);

ALTER TABLE subscriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE subscription_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE billing_settings ENABLE ROW LEVEL SECURITY;
DO $$ BEGIN
  REVOKE ALL ON subscriptions, subscription_payments, billing_settings FROM anon, authenticated;
EXCEPTION WHEN undefined_object THEN NULL; END $$;
