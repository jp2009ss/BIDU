-- Proposed upgrade only. Do not apply to the remote project without explicit approval.
-- Apply after waitlist-schema.sql and waitlist-hardening.sql, with registration closed.
begin;
alter table public.waitlist alter column whatsapp drop not null;
alter table public.waitlist drop constraint waitlist_consent_version_check;
alter table public.waitlist add constraint waitlist_consent_version_check
  check (consent_version in ('waitlist-v2','waitlist-v3','waitlist-v4'));
alter table public.waitlist add constraint waitlist_v4_no_campaign
  check (consent_version <> 'waitlist-v4' or (source = '' and campaign = ''));
-- Legacy records and evidence remain unchanged. RLS/grants/unique email unchanged.
commit;
