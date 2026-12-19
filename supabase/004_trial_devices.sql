-- ============================================================================
-- Prodige Finance — Essai gratuit unique par appareil
-- ============================================================================
-- Un appareil (empreinte envoyée par l'app) ne peut consommer l'essai de 14 jours
-- qu'une seule fois, quel que soit le compte utilisé. Sans cette table, créer un
-- nouveau compte (nouvel e-mail) suffisait pour obtenir un nouvel essai.
-- Volontairement sans clé étrangère vers profiles : l'historique doit survivre à la
-- suppression d'un compte ou au passage à une licence payante.

create table if not exists public.trial_devices (
  device_fingerprint text primary key,
  user_id uuid not null,
  platform text,
  created_at timestamptz not null default now()
);

create index if not exists idx_trial_devices_user_id on public.trial_devices(user_id);

-- Accès réservé au serveur (clé service_role) : aucune policy pour les clients.
alter table public.trial_devices enable row level security;
