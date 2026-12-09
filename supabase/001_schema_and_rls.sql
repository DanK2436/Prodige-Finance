-- ============================================================================
-- Prodige Finance — Schéma Supabase (PostgreSQL) & Row Level Security (RLS)
-- Références : Lot1_Documentation/lot1/02_securite.md & 07_base_de_donnees.md
-- ============================================================================

create extension if not exists "pgcrypto";

-- 1. Profils utilisateurs
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  phone text,
  company_name text,
  status text not null default 'active' check (status in ('active', 'suspended')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 2. Plans d'abonnement / licence
create table if not exists public.plans (
  id text primary key,
  name text not null,
  description text,
  duration_days int not null check (duration_days > 0),
  price_cents int not null check (price_cents >= 0),
  currency text not null default 'CDF',
  max_devices int not null default 1 check (max_devices > 0),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

-- 3. Licences
create table if not exists public.licenses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  plan_id text not null references public.plans(id),
  status text not null check (status in ('trial', 'active', 'expired', 'suspended')),
  starts_at timestamptz not null default now(),
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_licenses_user_id on public.licenses(user_id);
create index if not exists idx_licenses_expires_at on public.licenses(expires_at);

-- 4. Appareils liés aux licences
create table if not exists public.devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  license_id uuid not null references public.licenses(id) on delete cascade,
  device_fingerprint text not null,
  device_name text,
  platform text,
  last_seen timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (license_id, device_fingerprint)
);
create index if not exists idx_devices_user_id on public.devices(user_id);

-- 5. Paiements (MaishaPay) + trace confirmation e-mail Brevo
create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  plan_id text not null references public.plans(id),
  provider text not null default 'maishapay',
  provider_reference text unique,
  amount_cents int not null check (amount_cents >= 0),
  currency text not null default 'CDF',
  status text not null check (status in ('pending', 'paid', 'failed', 'refunded')),
  email_sent_at timestamptz,
  raw_response jsonb,
  created_at timestamptz not null default now(),
  paid_at timestamptz
);
create index if not exists idx_payments_user_id on public.payments(user_id);
create index if not exists idx_payments_status on public.payments(status);

-- 6. Administrateurs back-office & configuration OTP
create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text not null unique,
  role text not null check (role in ('super_admin', 'support')),
  otp_channel text not null default 'email' check (otp_channel in ('email', 'totp', 'both')),
  totp_secret text,
  totp_enabled boolean not null default false,
  is_configured boolean not null default false,
  created_at timestamptz not null default now()
);

-- 7. Codes OTP temporaires pour authentification Admin (hachés)
create table if not exists public.admin_otp_codes (
  id uuid primary key default gen_random_uuid(),
  email text not null,
  code_hash text not null,
  channel text not null default 'email',
  attempts int not null default 0,
  expires_at timestamptz not null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists idx_admin_otp_email on public.admin_otp_codes(email, created_at desc);

-- 8. Journal d'audit administrateur (immuable)
create table if not exists public.admin_audit (
  id bigserial primary key,
  admin_id text,
  action text not null,
  target text,
  details jsonb,
  ip_address text,
  created_at timestamptz not null default now()
);
create index if not exists idx_admin_audit_created_at on public.admin_audit(created_at desc);

-- 9. Sauvegardes cloud chiffrées côté client
create table if not exists public.backups (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  storage_path text not null,
  size_bytes bigint not null default 0,
  checksum text,
  created_at timestamptz not null default now()
);
create index if not exists idx_backups_user_id on public.backups(user_id);

-- 10. Analytique utilisateurs (événements application & conversions)
create table if not exists public.analytics_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.profiles(id) on delete set null,
  event_name text not null,
  platform text,
  app_version text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists idx_analytics_events_created_at on public.analytics_events(created_at desc);
create index if not exists idx_analytics_events_name on public.analytics_events(event_name);

-- ============================================================================
-- Activation Row Level Security (RLS) sur toutes les tables
-- ============================================================================
alter table public.profiles enable row level security;
alter table public.plans enable row level security;
alter table public.licenses enable row level security;
alter table public.devices enable row level security;
alter table public.payments enable row level security;
alter table public.admin_users enable row level security;
alter table public.admin_otp_codes enable row level security;
alter table public.admin_audit enable row level security;
alter table public.backups enable row level security;
alter table public.analytics_events enable row level security;

-- Politiques utilisateurs (moindre privilège)
create policy "own profile read"
  on public.profiles for select
  using (id = auth.uid());

create policy "own profile update"
  on public.profiles for update
  using (id = auth.uid())
  with check (id = auth.uid());

create policy "authenticated read active plans"
  on public.plans for select
  using (active = true);

create policy "own license read"
  on public.licenses for select
  using (user_id = auth.uid());

create policy "own devices read"
  on public.devices for select
  using (user_id = auth.uid());

create policy "own payments read"
  on public.payments for select
  using (user_id = auth.uid());

create policy "own backups all"
  on public.backups for all
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy "own analytics insert"
  on public.analytics_events for insert
  with check (user_id is null or user_id = auth.uid());

-- ============================================================================
-- Trigger : création automatique du profil + licence d'essai 14 j à l'inscription
-- ============================================================================
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, phone, company_name)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    new.raw_user_meta_data ->> 'phone',
    new.raw_user_meta_data ->> 'company_name'
  )
  on conflict (id) do nothing;

  insert into public.licenses (user_id, plan_id, status, starts_at, expires_at)
  values (
    new.id,
    'trial_14d',
    'trial',
    now(),
    now() + interval '14 days'
  );

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
