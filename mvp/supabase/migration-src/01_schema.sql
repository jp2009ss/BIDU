-- M2.2 candidate migration; local only. Never apply to the linked BIDU project.
create schema bidu_mvp;
create schema bidu_mvp_private;
create extension if not exists btree_gist with schema extensions;
set local search_path = pg_catalog, extensions, bidu_mvp;
create type bidu_mvp.profile_status as enum ('active','suspended','closed');
create type bidu_mvp.role as enum ('tutor','caregiver','admin');
create type bidu_mvp.species as enum ('dog','cat','other');
create type bidu_mvp.size as enum ('small','medium','large');
create type bidu_mvp.review_status as enum ('pending','approved','rejected','suspended');
create type bidu_mvp.walk_status as enum ('requested','accepted','rejected','expired','cancelled','in_progress','completed','no_show','interrupted');
create type bidu_mvp.privacy_event_type as enum ('notice_acknowledged','consent_granted','consent_revoked','rights_requested','rights_resolved');
create table bidu_mvp.profiles (
 user_id uuid primary key references auth.users(id) on delete restrict,
 display_name varchar(120) not null check(char_length(btrim(display_name)) between 2 and 120 and display_name=btrim(display_name)),
 status bidu_mvp.profile_status not null default 'active',
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table bidu_mvp.user_roles (
 user_id uuid not null references bidu_mvp.profiles(user_id) on delete restrict,
 role bidu_mvp.role not null, granted_at timestamptz not null default now(),
 granted_by uuid references bidu_mvp.profiles(user_id) on delete restrict, primary key(user_id,role)
);
create table bidu_mvp.pets (
 id uuid primary key default gen_random_uuid(), tutor_id uuid not null references bidu_mvp.profiles(user_id) on delete restrict,
 name varchar(80) not null check(char_length(btrim(name)) between 1 and 80 and name=btrim(name)),
 species bidu_mvp.species not null, size bidu_mvp.size not null, notes varchar(500),
 created_at timestamptz not null default now(), unique(id,tutor_id)
);
create table bidu_mvp.caregiver_profiles (
 user_id uuid primary key references bidu_mvp.profiles(user_id) on delete restrict,
 bio varchar(500), review_status bidu_mvp.review_status not null default 'pending',
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table bidu_mvp.availability_slots (
 id uuid primary key default gen_random_uuid(), caregiver_id uuid not null references bidu_mvp.caregiver_profiles(user_id) on delete restrict,
 start_at timestamptz not null, end_at timestamptz not null,
 check(isfinite(start_at) and isfinite(end_at) and end_at>start_at),
 exclude using gist(caregiver_id with =, tstzrange(start_at,end_at,'[)') with &&)
);
create table bidu_mvp.walks (
 id uuid primary key default gen_random_uuid(), tutor_id uuid not null references bidu_mvp.profiles(user_id) on delete restrict,
 caregiver_id uuid not null references bidu_mvp.caregiver_profiles(user_id) on delete restrict,
 start_at timestamptz not null, end_at timestamptz not null,
 status bidu_mvp.walk_status not null default 'requested',
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 request_key uuid not null, request_fingerprint bytea not null check(octet_length(request_fingerprint)=32),
 version bigint not null default 1 check(version>=1),
 unique(id,tutor_id), unique(tutor_id,request_key),
 check(tutor_id<>caregiver_id), check(isfinite(start_at) and isfinite(end_at) and end_at>start_at),
 exclude using gist(tutor_id with =,tstzrange(start_at,end_at,'[)') with &&) where(status in ('accepted','in_progress')),
 exclude using gist(caregiver_id with =,tstzrange(start_at,end_at,'[)') with &&) where(status in ('accepted','in_progress'))
);
create unique index walks_one_open_tutor on bidu_mvp.walks(tutor_id) where status='in_progress';
create unique index walks_one_open_caregiver on bidu_mvp.walks(caregiver_id) where status='in_progress';
create table bidu_mvp.walk_pets (
 walk_id uuid not null,pet_id uuid not null,tutor_id uuid not null references bidu_mvp.profiles(user_id) on delete restrict,
 primary key(walk_id,pet_id), foreign key(walk_id,tutor_id) references bidu_mvp.walks(id,tutor_id) on delete restrict,
 foreign key(pet_id,tutor_id) references bidu_mvp.pets(id,tutor_id) on delete restrict
);
create table bidu_mvp.walk_events (
 id uuid primary key default gen_random_uuid(),walk_id uuid not null references bidu_mvp.walks(id) on delete restrict,
 actor_id uuid references bidu_mvp.profiles(user_id) on delete restrict,
 from_status bidu_mvp.walk_status,to_status bidu_mvp.walk_status not null,
 operation_key uuid not null,version bigint not null check(version>=1),
 operation_fingerprint bytea not null check(octet_length(operation_fingerprint)=32),
 created_at timestamptz not null default now(),
 unique(walk_id,operation_key),unique(walk_id,version),
 check((version=1 and from_status is null and to_status='requested') or (version>1 and from_status is not null))
);
create table bidu_mvp.privacy_events (
 id uuid primary key default gen_random_uuid(),user_id uuid not null references bidu_mvp.profiles(user_id) on delete restrict,
 actor_id uuid references bidu_mvp.profiles(user_id) on delete restrict,
 event_type bidu_mvp.privacy_event_type not null,policy_version varchar(50),purpose_code varchar(50),
 created_at timestamptz not null default now(),
 check(event_type not in ('notice_acknowledged','consent_granted','consent_revoked') or nullif(btrim(policy_version),'') is not null),
 check(event_type not in ('consent_granted','consent_revoked') or nullif(btrim(purpose_code),'') is not null)
);
create table bidu_mvp_private.admin_events (
 id uuid primary key default gen_random_uuid(),actor_id uuid references bidu_mvp.profiles(user_id) on delete restrict,
 target_user_id uuid not null references bidu_mvp.profiles(user_id) on delete restrict,
 target_walk_id uuid references bidu_mvp.walks(id) on delete restrict,
 action varchar(40) not null check(action in ('grant_role','revoke_role','review_caregiver','suspend_profile','support_read','resolve_walk','privacy_request')),
 reason_code varchar(40) not null check(reason_code in ('local_test','role_management','caregiver_review','safety','support','rights')),
 operation_key uuid not null unique,operation_fingerprint bytea not null check(octet_length(operation_fingerprint)=32),
 result_code varchar(40) not null check(result_code in ('applied','read','no_change')),
 created_at timestamptz not null default now()
);
create index roles_grantor on bidu_mvp.user_roles(granted_by);
create index pets_owner on bidu_mvp.pets(tutor_id);
create index slots_owner_time on bidu_mvp.availability_slots(caregiver_id,start_at);
create index walks_tutor_time on bidu_mvp.walks(tutor_id,status,start_at);
create index walks_caregiver_time on bidu_mvp.walks(caregiver_id,status,start_at);
create index walk_pets_pet on bidu_mvp.walk_pets(pet_id,tutor_id);
create index walk_pets_owner on bidu_mvp.walk_pets(tutor_id);
create index walk_events_actor on bidu_mvp.walk_events(actor_id);
create index privacy_owner on bidu_mvp.privacy_events(user_id,created_at);
create index privacy_actor on bidu_mvp.privacy_events(actor_id);
create index admin_target on bidu_mvp_private.admin_events(target_user_id,created_at);
create index admin_actor on bidu_mvp_private.admin_events(actor_id);
create index admin_walk on bidu_mvp_private.admin_events(target_walk_id);
