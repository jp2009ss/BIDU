begin;
revoke all on public.waitlist from service_role;
grant select, insert on public.waitlist to service_role;
alter table public.waitlist drop constraint waitlist_consent_version_check;
alter table public.waitlist add constraint waitlist_consent_version_check check (consent_version in ('waitlist-v2','waitlist-v3'));
commit;
