-- Proposed upgrade after registration, collection-gate and retention. Owner-only administration.
begin;
set local lock_timeout = '5s';
create schema bidu_history;
revoke all on schema bidu_history from public, anon, authenticated, service_role;

-- A finite v4 campaign permits finite suppression without silently reopening old consents.
create table bidu_history.campaign (
  singleton boolean primary key check (singleton),
  salt uuid not null default gen_random_uuid(),
  starts_at timestamptz not null default transaction_timestamp(),
  closes_at timestamptz not null default transaction_timestamp() + interval '180 days',
  check (isfinite(starts_at) and closes_at between starts_at and starts_at + interval '180 days')
);
insert into bidu_history.campaign(singleton) values (true);

create table bidu_history.suppression (
  subject bytea primary key,
  reason text not null check (reason in ('revoked','deleted','expired','legal')),
  withdrawn_at timestamptz,
  deleted_at timestamptz,
  recorded_at timestamptz not null default transaction_timestamp() check (isfinite(recorded_at))
);
create table bidu_history.evidence (
  subject bytea primary key references bidu_history.suppression,
  consent_version text not null,
  consent_at timestamptz not null,
  basis text not null check (length(trim(basis)) between 1 and 240),
  decided_at timestamptz not null default transaction_timestamp(),
  last_reviewed_at timestamptz,
  review_at timestamptz not null,
  ends_at timestamptz not null,
  check (isfinite(ends_at) and decided_at < review_at and review_at <= ends_at)
);
alter table bidu_history.campaign enable row level security;
alter table bidu_history.suppression enable row level security;
alter table bidu_history.evidence enable row level security;

-- This runtime permit is outside the authoritative history. Fail closed after restart or clone.
create unlogged table bidu_private.recovery_permit (
  singleton boolean primary key check (singleton),
  database_oid oid not null,
  started_at timestamptz not null
);
alter table bidu_private.recovery_permit enable row level security;
revoke all on bidu_private.recovery_permit from public, anon, authenticated, service_role;
revoke all on all tables in schema bidu_history from public, anon, authenticated, service_role;

-- Persist the last accepted head across restarts. A clone has a different target identity.
create table bidu_private.recovery_receipt (
  singleton boolean primary key check(singleton),
  cluster_id bigint not null,
  database_oid oid not null,
  sequence bigint not null check(sequence > 0),
  manifest_hash text not null,
  reconciled_history bytea not null
);
alter table bidu_private.recovery_receipt enable row level security;
revoke all on bidu_private.recovery_receipt from public, anon, authenticated, service_role;

create function bidu_private.subject_key(address text) returns bytea
language sql stable strict set search_path = '' as $$
  select sha256(uuid_send(salt) || convert_to(lower(trim(address)), 'UTF8'))
  from bidu_history.campaign where singleton
$$;
create function bidu_private.reconciled() returns boolean
language sql stable set search_path = '' as $$
  select exists (select from bidu_private.recovery_permit p, bidu_history.campaign c
    where p.singleton and c.singleton and p.started_at = pg_postmaster_start_time()
      and p.database_oid = (select oid from pg_database where datname = current_database()))
$$;

-- Serialize lifecycle mutations on the campaign row. UPDATE creates a new tuple version,
-- so higher isolation levels reject stale writers with a retryable serialization failure.
create function bidu_private.lock_campaign() returns void
language plpgsql set search_path = '' as $$
begin
  perform 1 from bidu_collection_private.gate where id for share;
  if not found then raise exception 'gate unavailable'; end if;
  update bidu_history.campaign set singleton = true where singleton;
  if not found then raise exception 'history unavailable'; end if;
end;
$$;
create function bidu_private.guard_subject() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform bidu_private.lock_campaign();
  if not bidu_private.reconciled() or
     (select clock_timestamp() < starts_at or clock_timestamp() >= closes_at from bidu_history.campaign where singleton) then
    raise exception 'collection closed' using errcode = '55000';
  end if;
  if exists (select from bidu_history.suppression where subject = bidu_private.subject_key(new.email)) then
    return null;
  end if;
  return new;
end;
$$;
create trigger bidu_subject_guard before insert on public.waitlist
for each row execute function bidu_private.guard_subject();

create function bidu_private.record_delete() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  insert into bidu_history.suppression(subject,reason)
  values (bidu_private.subject_key(old.email),
          case when old.created_at <= now()-interval '180 days' then 'expired' else 'deleted' end)
  on conflict do nothing;
  return old;
end;
$$;
create trigger bidu_record_delete after delete on public.waitlist
for each row execute function bidu_private.record_delete();

create function bidu_private.withdraw(address text, disposition text) returns void
language plpgsql security definer set search_path = '' as $$
declare k bytea;
begin
  if disposition is null or disposition not in ('revoked','deleted') or nullif(trim(address),'') is null then
    raise exception 'invalid disposition';
  end if;
  perform bidu_private.lock_campaign();
  k := bidu_private.subject_key(address);
  insert into bidu_history.suppression as s(subject,reason,withdrawn_at,deleted_at)
  values (k,disposition,case when disposition='revoked' then now() end,
          case when disposition='deleted' then now() end)
  on conflict(subject) do update set
    reason = case when s.reason='deleted' then s.reason else excluded.reason end,
    withdrawn_at = coalesce(s.withdrawn_at,excluded.withdrawn_at),
    deleted_at = coalesce(s.deleted_at,excluded.deleted_at);
  delete from public.waitlist where email = lower(trim(address));
end;
$$;

-- Retain only original consent evidence. Repetition cannot extend either deadline.
create function bidu_private.hold_evidence(address text, justification text, review_on timestamptz, end_on timestamptz)
returns void language plpgsql security definer set search_path = '' as $$
declare w public.waitlist; k bytea;
begin
  perform bidu_private.lock_campaign();
  k := bidu_private.subject_key(address);
  if exists (select from bidu_history.evidence where subject=k and basis=justification
             and review_at=review_on and ends_at=end_on) then return; end if;
  select * into w from public.waitlist where email=lower(trim(address)) for update;
  if not found or w.created_at <= now()-interval '180 days' then raise exception 'evidence unavailable'; end if;
  insert into bidu_history.suppression(subject,reason) values(k,'legal');
  insert into bidu_history.evidence(subject,consent_version,consent_at,basis,review_at,ends_at)
  values(k,w.consent_version,w.consent_at,justification,review_on,end_on);
  delete from public.waitlist where id=w.id;
end;
$$;

-- Review may move the next review date only inside the original conservation period.
create function bidu_private.review_evidence(address text, next_review timestamptz)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform bidu_private.lock_campaign();
  update bidu_history.evidence set last_reviewed_at =
    case when review_at=next_review then last_reviewed_at else clock_timestamp() end,
    review_at=next_review
  where subject=bidu_private.subject_key(address) and review_at>clock_timestamp()
    and next_review between review_at and ends_at;
  if not found then raise exception 'review unavailable or outside term'; end if;
end;
$$;

create or replace function bidu_private.purge_waitlist() returns integer
language plpgsql security invoker set search_path = '' as $$
declare removed integer;
begin
  perform bidu_private.lock_campaign();
  delete from public.waitlist where created_at <= now()-interval '180 days'
    or exists (select from bidu_history.suppression where subject=bidu_private.subject_key(email));
  get diagnostics removed = row_count;
  delete from bidu_history.evidence where least(review_at,ends_at) <= now();
  delete from bidu_history.suppression s where s.recorded_at <= now()-interval '180 days'
    and not exists (select from bidu_history.evidence e where e.subject=s.subject);
  return removed;
end;
$$;

-- Canonical checkpoint of the current independent control history, including its salt and holds.
create function bidu_private.history_digest() returns bytea language sql stable
set search_path = '' set timezone = 'UTC' set bytea_output = 'hex' set datestyle = 'ISO, YMD' as $$
  select sha256(convert_to(jsonb_build_array(to_jsonb(c),
    (select jsonb_agg(to_jsonb(s) order by subject) from bidu_history.suppression s),
    (select jsonb_agg(to_jsonb(e) order by subject) from bidu_history.evidence e))::text,'UTF8'))
  from bidu_history.campaign c where singleton
$$;
create function bidu_private.begin_recovery() returns void language plpgsql set search_path = '' as $$
begin
  update bidu_collection_private.gate set opened=false where id;
  perform bidu_private.lock_campaign();
  delete from bidu_private.recovery_permit;
end;
$$;
create function bidu_private.reconcile(expected_digest bytea) returns void
language plpgsql set search_path = '' as $$
begin
  perform bidu_private.lock_campaign();
  if expected_digest is null or bidu_private.history_digest() is distinct from expected_digest then
    raise exception 'authoritative history unavailable or inconsistent';
  end if;
  perform bidu_private.purge_waitlist();
  insert into bidu_private.recovery_permit
    select true,oid,pg_postmaster_start_time() from pg_database where datname=current_database()
    on conflict(singleton) do update set database_oid=excluded.database_oid, started_at=excluded.started_at;
end;
$$;

-- Owner-only selection. Keep the transaction open through dispatch to serialize with withdrawal.
create function bidu_private.recipients() returns table(email text, whatsapp text)
language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from bidu_collection_private.gate where id for share;
  if not found then raise exception 'gate unavailable'; end if;
  perform 1 from bidu_history.campaign where singleton for share;
  if not bidu_private.reconciled() then raise exception 'recovery incomplete'; end if;
  if not exists (select from bidu_history.campaign where singleton and
                 starts_at <= clock_timestamp() and clock_timestamp() < closes_at) then return; end if;
  return query select w.email,w.whatsapp from public.waitlist w where w.created_at > clock_timestamp()-interval '180 days'
    and not exists (select from bidu_history.suppression s where s.subject=bidu_private.subject_key(w.email));
end;
$$;
-- Revalidate each queued address immediately before handing it to the provider.
create function bidu_private.recipient_for_dispatch(address text) returns table(email text, whatsapp text)
language sql volatile security invoker set search_path = '' as $$
  select r.email,r.whatsapp from bidu_private.recipients() r where r.email=lower(trim(address))
$$;
revoke all on all functions in schema bidu_private from public, anon, authenticated, service_role;
-- Group roles have no login and no default members.
create role bidu_privacy_operator nologin;
create role bidu_communications nologin;
grant usage on schema bidu_private to bidu_privacy_operator, bidu_communications;
grant execute on function bidu_private.withdraw(text,text),
  bidu_private.hold_evidence(text,text,timestamptz,timestamptz),
  bidu_private.review_evidence(text,timestamptz) to bidu_privacy_operator;
grant execute on function bidu_private.recipients(), bidu_private.recipient_for_dispatch(text) to bidu_communications;
revoke all on public.waitlist from public, anon, authenticated, service_role;

create or replace function public.waitlist_public_count() returns bigint language sql stable
security definer set search_path = '' as $$
  select count(*) from public.waitlist w where bidu_private.reconciled()
    and w.created_at > statement_timestamp()-interval '180 days'
    and not exists (select from bidu_history.suppression where subject=bidu_private.subject_key(w.email))
$$;
revoke all on function public.waitlist_public_count() from public, anon, authenticated, service_role;
grant execute on function public.waitlist_public_count() to service_role;
commit;
