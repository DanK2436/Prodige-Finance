-- ============================================================================
-- Prodige Finance — Table de Trésorerie & Retraits Admin (Payouts B2C)
-- ============================================================================

create table if not exists public.admin_withdrawals (
  id uuid primary key default gen_random_uuid(),
  admin_email text not null,
  provider text not null,
  channel text not null,
  destination text not null,
  account_name text not null default '',
  amount_cents int not null check (amount_cents > 0),
  currency text not null default 'CDF',
  status text not null check (status in ('pending', 'completed', 'failed')),
  provider_reference text unique,
  raw_response jsonb,
  created_at timestamptz not null default now(),
  completed_at timestamptz
);

create index if not exists idx_admin_withdrawals_created_at
  on public.admin_withdrawals(created_at desc);

alter table public.admin_withdrawals enable row level security;
