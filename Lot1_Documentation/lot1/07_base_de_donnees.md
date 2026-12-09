# 07 — Base de données

## 1. Stratégie
- **Local** : SQLite chiffré (SQLCipher), source de vérité pour le travail quotidien.
- **Cloud (Supabase / Postgres)** : comptes, licences, paiements, sauvegardes.
- Identifiants en **UUID** générés côté client (évite les conflits de synchro).
- Colonnes communes : `created_at`, `updated_at`, `deleted_at` (suppression logique), `sync_status` (`pending`/`synced`).
- Montants stockés en **entiers (plus petite unité)** pour éviter les erreurs d'arrondi.

## 2. Schéma SQLite local
```sql
PRAGMA foreign_keys = ON;

CREATE TABLE company (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, address TEXT, phone TEXT, email TEXT,
  tax_id TEXT, currency TEXT NOT NULL DEFAULT 'USD', logo_path TEXT,
  invoice_prefix TEXT DEFAULT 'FAC', created_at TEXT, updated_at TEXT
);

CREATE TABLE users (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, email TEXT,
  role TEXT NOT NULL CHECK(role IN ('owner','accountant','seller','viewer')),
  active INTEGER DEFAULT 1, created_at TEXT, updated_at TEXT, deleted_at TEXT
);

CREATE TABLE categories (
  id TEXT PRIMARY KEY, name TEXT NOT NULL,
  type TEXT NOT NULL CHECK(type IN ('product','expense')),
  created_at TEXT, updated_at TEXT, deleted_at TEXT, sync_status TEXT DEFAULT 'pending'
);

CREATE TABLE suppliers (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, phone TEXT, email TEXT, address TEXT,
  created_at TEXT, updated_at TEXT, deleted_at TEXT, sync_status TEXT DEFAULT 'pending'
);

CREATE TABLE customers (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, phone TEXT, email TEXT, address TEXT, tax_id TEXT,
  created_at TEXT, updated_at TEXT, deleted_at TEXT, sync_status TEXT DEFAULT 'pending'
);

CREATE TABLE products (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, sku TEXT UNIQUE, barcode TEXT,
  category_id TEXT REFERENCES categories(id), supplier_id TEXT REFERENCES suppliers(id),
  unit TEXT DEFAULT 'pièce',
  purchase_price INTEGER NOT NULL DEFAULT 0, sale_price INTEGER NOT NULL DEFAULT 0,
  tax_rate REAL DEFAULT 0, stock_qty REAL NOT NULL DEFAULT 0, alert_qty REAL DEFAULT 0,
  avg_cost INTEGER DEFAULT 0, photo_path TEXT, is_service INTEGER DEFAULT 0,
  created_at TEXT, updated_at TEXT, deleted_at TEXT, sync_status TEXT DEFAULT 'pending'
);
CREATE INDEX idx_products_name ON products(name);
CREATE INDEX idx_products_barcode ON products(barcode);

CREATE TABLE stock_movements (
  id TEXT PRIMARY KEY, product_id TEXT NOT NULL REFERENCES products(id),
  type TEXT NOT NULL CHECK(type IN ('in','out','adjust','inventory')),
  quantity REAL NOT NULL, unit_cost INTEGER, reason TEXT,
  ref_type TEXT, ref_id TEXT,           -- facture, achat, ajustement
  user_id TEXT, created_at TEXT, sync_status TEXT DEFAULT 'pending'
);

CREATE TABLE invoices (
  id TEXT PRIMARY KEY, number TEXT UNIQUE NOT NULL,
  doc_type TEXT DEFAULT 'invoice' CHECK(doc_type IN ('invoice','quote','delivery','credit_note')),
  customer_id TEXT REFERENCES customers(id), issue_date TEXT NOT NULL, due_date TEXT,
  status TEXT NOT NULL DEFAULT 'draft'
    CHECK(status IN ('draft','sent','partial','paid','cancelled')),
  subtotal INTEGER DEFAULT 0, discount INTEGER DEFAULT 0, tax_total INTEGER DEFAULT 0,
  total INTEGER DEFAULT 0, paid_total INTEGER DEFAULT 0, currency TEXT, notes TEXT,
  user_id TEXT, created_at TEXT, updated_at TEXT, deleted_at TEXT, sync_status TEXT DEFAULT 'pending'
);

CREATE TABLE invoice_items (
  id TEXT PRIMARY KEY, invoice_id TEXT NOT NULL REFERENCES invoices(id) ON DELETE CASCADE,
  product_id TEXT REFERENCES products(id), description TEXT NOT NULL,
  quantity REAL NOT NULL, unit_price INTEGER NOT NULL, discount INTEGER DEFAULT 0,
  tax_rate REAL DEFAULT 0, line_total INTEGER NOT NULL
);

CREATE TABLE accounts (          -- caisse, banque, mobile money
  id TEXT PRIMARY KEY, name TEXT NOT NULL,
  type TEXT CHECK(type IN ('cash','bank','mobile')), balance INTEGER DEFAULT 0,
  currency TEXT, created_at TEXT, updated_at TEXT, sync_status TEXT DEFAULT 'pending'
);

CREATE TABLE payments (
  id TEXT PRIMARY KEY, invoice_id TEXT REFERENCES invoices(id), account_id TEXT REFERENCES accounts(id),
  amount INTEGER NOT NULL, method TEXT, paid_at TEXT NOT NULL, reference TEXT,
  created_at TEXT, sync_status TEXT DEFAULT 'pending'
);

CREATE TABLE expenses (
  id TEXT PRIMARY KEY, date TEXT NOT NULL, amount INTEGER NOT NULL,
  category_id TEXT REFERENCES categories(id), supplier_id TEXT REFERENCES suppliers(id),
  account_id TEXT REFERENCES accounts(id), method TEXT, receipt_path TEXT, note TEXT,
  recurring_rule TEXT,                  -- ex. 'monthly'
  created_at TEXT, updated_at TEXT, deleted_at TEXT, sync_status TEXT DEFAULT 'pending'
);

CREATE TABLE purchases (
  id TEXT PRIMARY KEY, supplier_id TEXT REFERENCES suppliers(id), date TEXT, total INTEGER,
  status TEXT, created_at TEXT, sync_status TEXT DEFAULT 'pending'
);
CREATE TABLE purchase_items (
  id TEXT PRIMARY KEY, purchase_id TEXT REFERENCES purchases(id) ON DELETE CASCADE,
  product_id TEXT REFERENCES products(id), quantity REAL, unit_cost INTEGER
);

CREATE TABLE audit_log (
  id TEXT PRIMARY KEY, user_id TEXT, action TEXT, entity TEXT, entity_id TEXT,
  before_json TEXT, after_json TEXT, created_at TEXT
);

CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT);

CREATE TABLE sync_queue (
  id INTEGER PRIMARY KEY AUTOINCREMENT, entity TEXT, entity_id TEXT,
  op TEXT CHECK(op IN ('upsert','delete')), payload TEXT, created_at TEXT, attempts INTEGER DEFAULT 0
);
```

### Transaction type : valider une facture
```sql
BEGIN;
  UPDATE invoices SET status='sent' WHERE id=:id;
  INSERT INTO stock_movements(...)  -- une sortie par ligne produit
  UPDATE products SET stock_qty = stock_qty - :qty WHERE id=:pid;
  INSERT INTO audit_log(...);
COMMIT;
```

## 3. Schéma Supabase (Postgres)
```sql
create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text, phone text, company_name text,
  status text not null default 'active' check (status in ('active','suspended')),
  created_at timestamptz default now()
);

create table plans (
  id text primary key, name text not null, duration_days int not null,
  price_cents int not null, currency text not null default 'USD', max_devices int not null default 1
);

create table licenses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references profiles(id) on delete cascade,
  plan_id text references plans(id),
  status text not null check (status in ('trial','active','expired','suspended')),
  starts_at timestamptz not null, expires_at timestamptz not null,
  created_at timestamptz default now()
);

create table devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references profiles(id) on delete cascade,
  license_id uuid references licenses(id) on delete cascade,
  device_fingerprint text not null, platform text, last_seen timestamptz,
  unique (license_id, device_fingerprint)
);

create table payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references profiles(id),
  plan_id text references plans(id),
  provider text not null default 'maishapay',
  provider_reference text unique,        -- idempotence
  amount_cents int not null, currency text not null,
  status text not null check (status in ('pending','paid','failed','refunded')),
  raw_response jsonb, created_at timestamptz default now(), paid_at timestamptz
);

create table admin_users (
  user_id uuid primary key references auth.users(id),
  role text not null check (role in ('super_admin','support'))
);

create table admin_audit (
  id bigserial primary key, admin_id uuid, action text, target text, details jsonb,
  created_at timestamptz default now()
);

create table backups (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references profiles(id) on delete cascade,
  storage_path text not null, size_bytes bigint, created_at timestamptz default now()
);

-- RLS
alter table profiles enable row level security;
alter table licenses enable row level security;
alter table payments enable row level security;
alter table devices  enable row level security;
alter table backups  enable row level security;
alter table admin_users enable row level security;
alter table admin_audit enable row level security;

create policy "own profile" on profiles for select using (id = auth.uid());
create policy "own profile update" on profiles for update using (id = auth.uid());
create policy "own license read" on licenses for select using (user_id = auth.uid());
create policy "own payments read" on payments for select using (user_id = auth.uid());
create policy "own devices read" on devices for select using (user_id = auth.uid());
create policy "own backups" on backups for all using (user_id = auth.uid());
-- aucune politique d'écriture sur licenses/payments : seul le serveur (service_role) écrit.
```

## 4. Synchronisation
- Écritures locales → `sync_queue` → envoi par lots quand le réseau est disponible.
- Résolution de conflit : « dernière modification gagne » sur `updated_at`, sauf pour stocks et paiements (journaux d'événements, jamais écrasés).
- Sauvegarde cloud = fichier SQLite chiffré dans Supabase Storage (version simple, livrée en priorité).
