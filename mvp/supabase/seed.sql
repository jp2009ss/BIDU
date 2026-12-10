-- Synthetic local fixtures only; no password or usable remote identity.
-- Execute only through local reset, never via linked project.
insert into auth.users(id,aud,role,email,created_at,updated_at)
select ('10000000-0000-4000-8000-00000000000'||i)::uuid,'authenticated','authenticated','fixture-'||i||'@example.invalid',now(),now() from generate_series(1,7) i;
insert into bidu_mvp.profiles(user_id,display_name,status)
select id,'Fixture '||right(id::text,1),case when right(id::text,1)='7' then 'suspended'::bidu_mvp.profile_status else 'active'::bidu_mvp.profile_status end from auth.users where email like 'fixture-%@example.invalid';
insert into bidu_mvp.user_roles(user_id,role)
select ('10000000-0000-4000-8000-00000000000'||i)::uuid,r::bidu_mvp.role from (values(1,'tutor'),(2,'tutor'),(3,'caregiver'),(4,'caregiver'),(5,'tutor'),(5,'caregiver'),(6,'admin'),(7,'tutor')) as x(i,r);
insert into bidu_mvp.caregiver_profiles(user_id,bio,review_status)
select user_id,'Fixture sintética','approved' from bidu_mvp.user_roles where role='caregiver';
insert into bidu_mvp.pets(id,tutor_id,name,species,size) values
('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','Pet A','dog','small'),
('20000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000002','Pet B','dog','medium'),
('20000000-0000-4000-8000-000000000005','10000000-0000-4000-8000-000000000005','Pet C','dog','large');
insert into bidu_mvp.availability_slots(caregiver_id,start_at,end_at)
select user_id,now()+interval '1 day',now()+interval '2 days' from bidu_mvp.caregiver_profiles;
