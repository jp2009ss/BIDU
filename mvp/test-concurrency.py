#!/usr/bin/env python3
"""Real two-session regression, localhost-only, synthetic fixtures.
Uses psql installed on runner; no remote credentials or external Python deps.
"""
import os
import subprocess
import threading
import concurrent.futures

ENV = dict(os.environ)
# Remove libpq routing overrides and use the fixed loopback endpoint.
for name in list(ENV):
    if name.startswith("PG"):
        del ENV[name]
ENV.update(PGPASSWORD="postgres", PGCONNECT_TIMEOUT="5", PGOPTIONS="-c statement_timeout=10000 -c lock_timeout=8000")
BASE = ["psql", "-X", "-qAt", "-v", "ON_ERROR_STOP=1", "-v", "VERBOSITY=verbose", "-h", "127.0.0.1", "-p", "55322", "-U", "postgres", "-d", "postgres"]
def run(sql, expected=None):
    p = subprocess.run(BASE, input=sql, text=True, capture_output=True, env=ENV, timeout=20)
    if expected:
        if p.returncode == 0 or expected not in p.stderr:
            raise AssertionError("expected SQLSTATE " + expected + ": " + p.stderr)
    elif p.returncode:
        raise AssertionError(p.stderr)
    return p.stdout.strip()
def actor(i):
    uid = f"10000000-0000-4000-8000-00000000000{i}"
    return f"set role authenticated; set request.jwt.claim.sub='{uid}';"
# Anchor intervals to actual seed availability, not UTC midnight or wall clock drift.
anchor = run("select extract(epoch from min(start_at))::bigint from bidu_mvp.availability_slots;")
assert anchor.isdigit(), "missing synthetic slot"
def request(t,c,k):
    return run(actor(t)+f"select bidu_mvp.request_walk('10000000-0000-4000-8000-00000000000{c}',to_timestamp({anchor})+interval '1 hour',to_timestamp({anchor})+interval '2 hours',array['20000000-0000-4000-8000-00000000000{t}'::uuid],'{k}') ->> 'id';")
def pair(sqls):
    barrier=threading.Barrier(2)
    def task(sql):
        barrier.wait(timeout=5)
        return subprocess.run(BASE,input=sql,text=True,capture_output=True,env=ENV,timeout=20)
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        return list(pool.map(task,sqls))
def accept(w,k):
    return actor(3)+f"select bidu_mvp.transition_walk('{w}','accepted',1,'{k}');"
# Two distinct tutors and overlapping reservations for one caregiver.
w1=request(1,3,"40000000-0000-4000-8000-000000000001")
w2=request(2,3,"40000000-0000-4000-8000-000000000002")
out=pair([accept(w1,"40000000-0000-4000-8000-000000000003"),accept(w2,"40000000-0000-4000-8000-000000000004")])
assert sum(p.returncode==0 for p in out)==1, [p.stderr for p in out]
assert all(p.returncode==0 or "23P01" in p.stderr for p in out), [p.stderr for p in out]
assert run("select count(*) from bidu_mvp.walks where status='accepted';")=="1"
assert run("select count(*) from bidu_mvp.walk_events;")=="3"
print("PASS competing acceptance: exactly one reservation, no orphan event")
# Both sessions retry the same request key on another nonoverlapping interval.
sql=actor(5)+f"""select bidu_mvp.request_walk('10000000-0000-4000-8000-000000000004',to_timestamp({anchor})+interval '3 hours',to_timestamp({anchor})+interval '4 hours',array['20000000-0000-4000-8000-000000000005'::uuid],'40000000-0000-4000-8000-000000000005') ->> 'id';"""
out=pair([sql,sql])
assert all(p.returncode==0 for p in out), [p.stderr for p in out]
assert out[0].stdout.strip()==out[1].stdout.strip()
assert run("select count(*) from bidu_mvp.walks where request_key='40000000-0000-4000-8000-000000000005';")=="1"
print("PASS concurrent identical request: one walk")
# This database is disposable, and the workflow stops it without backup.
