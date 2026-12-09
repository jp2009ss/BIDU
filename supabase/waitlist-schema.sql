-- Aplicar exclusivamente ao projeto BIDU, antes de publicar a função.
begin;
create table public.waitlist (
  id uuid primary key default gen_random_uuid(),
  nome text not null check (char_length(nome) between 2 and 120),
  email text not null unique check (char_length(email) <= 254 and email = lower(trim(email))),
  whatsapp text not null check (whatsapp ~ '^55[1-9][0-9]{9,10}$'),
  perfil text not null check (perfil in ('Tutor','Cuidador')),
  source text not null check (char_length(source) <= 100),
  campaign text not null check (char_length(campaign) <= 100),
  consent_version text not null check (consent_version = 'waitlist-v2'),
  consent_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
alter table public.waitlist enable row level security;
revoke all on public.waitlist from public, anon, authenticated;
grant select, insert on public.waitlist to service_role;
commit;
