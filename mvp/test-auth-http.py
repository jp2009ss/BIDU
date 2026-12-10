#!/usr/bin/env python3
"""Local GoTrue + PostgREST end-to-end regression. No external dependencies.
Run after pgTAP and concurrency, on a disposable unlinked stack only.
Never print keys, passwords, JWTs or response bodies.
"""
import json
import os
import secrets
import subprocess
import urllib.request
import urllib.error
import uuid
from pathlib import Path

BASE = "http://127.0.0.1:55321"
assert not Path("supabase/.temp/project-ref").exists(), "linked workspace forbidden"
assert Path("supabase/config.toml").is_file(), "run from mvp/"
# Do not follow redirects or honor HTTP proxy variables.
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
status = subprocess.run(["supabase", "status", "-o", "env"], capture_output=True, text=True, check=True, timeout=30).stdout
values = dict(line.split("=", 1) for line in status.splitlines() if "=" in line)
def value(name):
    return values.get(name, "").strip().strip('"').strip("'")
assert value("API_URL") in (BASE, "http://localhost:55321"), "unexpected stack endpoint"
anon, service = value("ANON_KEY"), value("SERVICE_ROLE_KEY")
assert anon and service and anon != service, "local keys unavailable"

def request(path, method="GET", token=None, data=None, admin=False, schema="bidu_mvp"):
    assert path.startswith("/") and not path.startswith("//")
    key = service if admin else anon
    headers = {"apikey": key, "Authorization": "Bearer " + (token or key), "Content-Type": "application/json"}
    if path.startswith("/rest/"):
        headers.update({"Accept-Profile": schema, "Content-Profile": schema})
    req = urllib.request.Request(BASE + path, data=None if data is None else json.dumps(data).encode(), headers=headers, method=method)
    try:
        with opener.open(req, timeout=10) as res:
            body = res.read()
            return res.status, json.loads(body) if body else None
    except urllib.error.HTTPError as exc:
        # Do not log response bodies, which may contain sensitive fields.
        exc.close()
        return exc.code, None

def expect(label, result, codes, predicate=lambda body: True):
    code, body = result
    assert code in codes and predicate(body), f"{label}: unexpected HTTP status or result ({code})"
    print("PASS HTTP " + label)
    return body

# The seven fixed SQL fixtures are intentionally not login accounts.
# GoTrue v2.178.0 FindUserByID filters instance_id = zero UUID.
# Reproduce the original failure with a read-only probe, then create independent
# HTTP identities through GoTrue itself (including auth.identities).
def sql(statement):
    env = {k:v for k,v in os.environ.items() if not k.startswith("PG")}
    env.update(PGPASSWORD="postgres", PGCONNECT_TIMEOUT="5", PGOPTIONS="-c statement_timeout=10000")
    result = subprocess.run(["psql","-X","-qAt","-v","ON_ERROR_STOP=1","-h","127.0.0.1","-p","55322","-U","postgres","-d","postgres"],input=statement,text=True,capture_output=True,env=env,timeout=20)
    assert result.returncode == 0, "local SQL fixture preparation failed"
    return result.stdout.strip()

legacy = "10000000-0000-4000-8000-000000000001"
evidence = sql("select count(*) || ':' || count(*) filter (where instance_id is null) || ':' || count(*) filter (where instance_id='00000000-0000-0000-0000-000000000000'::uuid) from auth.users where id='"+legacy+"';")
assert evidence == "1:1:0", "original seed instance_id hypothesis not confirmed"
code, _ = request("/auth/v1/admin/users/"+legacy,admin=True)
assert code == 404, f"original lookup did not reproduce HTTP 404 ({code})"
print("DIAG seed exists in SQL, instance_id NULL, excluded by GoTrue zero-instance lookup; admin GET returned 404")

identities = {}
def uid(i):
    return identities[i]

def provision(i):
    password = secrets.token_urlsafe(32)
    email = f"http-fixture-{i}@example.invalid"
    code, body = request("/auth/v1/admin/users","POST",data={"email":email,"password":password,"email_confirm":True},admin=True)
    assert code == 200 and isinstance(body,dict), f"GoTrue local create failed ({code})"
    user_id = str(uuid.UUID(body["id"]))
    assert body.get("email")==email, "unexpected created identity"
    assert user_id not in identities.values(), "duplicate identity"
    identities[i] = user_id
    # Only the disposable app schema is provisioned by privileged loopback SQL.
    # Never edit Auth internals or grant the service key to application clients.
    app_status = "suspended" if i == 7 else "active"
    sql(f"""begin;
    insert into bidu_mvp.profiles(user_id,display_name,status) values ('{user_id}','HTTP Fixture {i}','{app_status}');
    insert into bidu_mvp.user_roles(user_id,role) values ('{user_id}','tutor');
    commit;""")
    code, user = request("/auth/v1/admin/users/"+user_id,admin=True)
    assert code == 200 and user.get("id")==user_id, "new identity not discoverable"
    assert sql(f"select count(*) from auth.identities where user_id='{user_id}' and provider='email';") == "1", "missing GoTrue email identity"
    print("SETUP GoTrue identity created and retrieved, email identity present: fixture "+str(i))
    return email,password
def login(i, email, password):
    body = expect("signed password session fixture " + str(i), request("/auth/v1/token?grant_type=password", "POST", data={"email":email,"password":password}), (200,), lambda b: isinstance(b,dict) and bool(b.get("access_token")) and b.get("user",{}).get("id")==uid(i))
    return body["access_token"]

email1,pw1=provision(1)
email2,pw2=provision(2)
email7,pw7=provision(7)
t1=login(1,email1,pw1)
t2=login(2,email2,pw2)
t7=login(7,email7,pw7)
expect("wrong password rejected",request("/auth/v1/token?grant_type=password","POST",data={"email":email1,"password":secrets.token_urlsafe(32)}),(400,401))
expect("Auth user matches signed subject",request("/auth/v1/user",token=t1),(200,),lambda b:b.get("id")==uid(1))
profiles="/rest/v1/profiles?select=user_id,display_name,status"
expect("anonymous profile read denied",request(profiles),(401,403))
expect("invalid JWT rejected",request(profiles,token="invalid.jwt.token"),(401,403))
expect("tutor one sees own profile only",request(profiles,token=t1),(200,),lambda b:[r["user_id"] for r in b]==[uid(1)])
expect("tutor two sees own profile only",request(profiles,token=t2),(200,),lambda b:[r["user_id"] for r in b]==[uid(2)])
expect("cross-user profile invisible",request(profiles+"&user_id=eq."+uid(2),token=t1),(200,),lambda b:b==[])
expect("suspended signed identity has no profile access",request(profiles,token=t7),(200,),lambda b:b==[])
rpc="/rest/v1/rpc/save_pet"
payload={"p_id":None,"p_name":"HTTP fixture","p_species":"dog","p_size":"small","p_notes":None}
pet=expect("authenticated RPC derives subject",request(rpc,"POST",t1,payload),(200,),lambda b:isinstance(b,str) and bool(uuid.UUID(b)))
pets="/rest/v1/pets?select=id,tutor_id&id=eq."+pet
expect("RPC pet belongs to signed tutor",request(pets,token=t1),(200,),lambda b:len(b)==1 and b[0]["tutor_id"]==uid(1))
expect("foreign pet invisible",request(pets,token=t2),(200,),lambda b:b==[])
expect("foreign pet RPC denied",request(rpc,"POST",t2,{**payload,"p_id":pet}),(403,))
expect("suspended identity RPC denied",request(rpc,"POST",t7,payload),(403,))
expect("anonymous RPC denied",request(rpc,"POST",data=payload),(401,403))
expect("private helper not exposed",request("/rest/v1/rpc/request_subject","POST",t1,{},schema="bidu_mvp_private"),(400,403,404,406))
expect("direct audit read unavailable",request("/rest/v1/admin_events?select=id",token=t1,schema="bidu_mvp_private"),(400,403,404,406))
expect("own pet RPC deletion",request("/rest/v1/rpc/delete_pet","POST",t1,{"p_id":pet}),(200,204))
print("HTTP authentication suite complete")
