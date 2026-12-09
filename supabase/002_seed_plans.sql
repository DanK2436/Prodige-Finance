-- ============================================================================
-- Prodige Finance — Données initiales des plans de licence (CDF par défaut)
-- ============================================================================

insert into public.plans (id, name, description, duration_days, price_cents, currency, max_devices, active)
values
  ('trial_14d', 'Essai gratuit 14 jours', 'Accès complet pendant 14 jours sur 1 appareil.', 14, 0, 'CDF', 1, true),
  ('monthly', 'Abonnement Mensuel', 'Toutes les fonctionnalités pour 30 jours sur 2 appareils.', 30, 35000, 'CDF', 2, true),
  ('annual', 'Abonnement Annuel', 'Toutes les fonctionnalités pour 365 jours sur 3 appareils (2 mois offerts).', 365, 350000, 'CDF', 3, true),
  ('full_software', 'Logiciel Complet (Licence perpétuelle)', 'Acquisition complète du logiciel Prodige Finance pour 5 appareils.', 36500, 950000, 'CDF', 5, true)
on conflict (id) do update
set
  name = excluded.name,
  description = excluded.description,
  duration_days = excluded.duration_days,
  price_cents = excluded.price_cents,
  currency = excluded.currency,
  max_devices = excluded.max_devices,
  active = excluded.active;
