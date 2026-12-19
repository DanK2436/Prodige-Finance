-- ============================================================================
-- Prodige Finance — Configuration admin persistée + durcissement RLS
-- ============================================================================
-- 1. La configuration de la console admin (e-mail, mot de passe haché, OTP,
--    verrouillage après échecs) était gardée dans un fichier local du serveur.
--    Sur Netlify (fonctions sans disque), elle revenait à la valeur par défaut à
--    chaque démarrage : mot de passe d'origine et OTP désactivé. Elle est
--    désormais stockée ici, sur une seule ligne.
-- 2. Un client pouvait modifier toute sa ligne de profil, y compris « status » :
--    un compte suspendu pouvait se réactiver lui-même. Seuls les champs
--    d'identité restent modifiables par le client.

-- 1. Configuration admin (ligne unique id = 1), accès serveur uniquement
create table if not exists public.admin_settings (
  id smallint primary key default 1 check (id = 1),
  config jsonb not null,
  updated_at timestamptz not null default now()
);
alter table public.admin_settings enable row level security;
-- Aucune policy : seule la clé service_role (serveur) y accède.

-- Codes OTP : purge automatique des codes expirés depuis plus d'un jour
create index if not exists idx_admin_otp_expires on public.admin_otp_codes(expires_at);

create or replace function public.purge_expired_admin_otp()
returns void
language sql
security definer
set search_path = public
as $$
  delete from public.admin_otp_codes where expires_at < now() - interval '1 day';
$$;
revoke all on function public.purge_expired_admin_otp() from public, anon, authenticated;

-- 2. Profils : le client ne peut modifier que ses champs d'identité
revoke update on public.profiles from anon, authenticated;
grant update (full_name, phone, company_name, updated_at) on public.profiles to authenticated;

-- Le statut (actif / suspendu) n'est modifiable que par le serveur (service_role).
create or replace function public.protect_profile_status()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.status is distinct from old.status
     and coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role'
     and current_user not in ('postgres', 'service_role', 'supabase_admin') then
    raise exception 'Modification du statut réservée à l''administration';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_protect_profile_status on public.profiles;
create trigger trg_protect_profile_status
  before update on public.profiles
  for each row execute function public.protect_profile_status();

-- 3. Recherche d'un compte par e-mail pour le paiement public (réservée au serveur).
--    Remplace un parcours paginé de auth.users limité aux 200 premiers comptes.
create or replace function public.get_user_id_by_email(p_email text)
returns uuid
language sql
security definer
set search_path = public, auth
stable
as $$
  select id from auth.users where lower(email) = lower(trim(p_email)) limit 1;
$$;
revoke all on function public.get_user_id_by_email(text) from public, anon, authenticated;
grant execute on function public.get_user_id_by_email(text) to service_role;
