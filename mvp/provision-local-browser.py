#!/usr/bin/env python3
# Disposable local fixtures only. No credentials printed or committed.
import json, os, secrets, subprocess, urllib.request, uuid
from pathlib import Path
assert not Path("supabase/.temp/project-ref").exists()
assert Path("supabase/config.toml").is_file()
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,*args,**kwargs): return None
opener=urllib.request.build_opener(urllib.request.ProxyHandler({}),NoRedirect())
values=dict(x.split("=",1) for x in subprocess.run(["supabase","status","-o","env"],capture_output=True,text=True,check=True,timeout=30).stdout.splitlines() if "=" in x)
def val(k): return values.get(k,"").strip().strip('"').strip("'")
assert val("API_URL") in ("http://127.0.0.1:55321","http://localhost:55321")
anon,service=val("ANON_KEY"),val("SERVICE_ROLE_KEY")
assert anon and service and anon!=service
users={}
for label,role,status in [("tutor","tutor","active"),("tutor2","tutor","active"),("caregiver","caregiver","active"),("caregiver2","caregiver","active"),("admin","admin","active"),("suspended","tutor","suspended")]:
    email=f"browser-{label}@example.invalid"; password=secrets.token_urlsafe(32)
    req=urllib.request.Request("http://127.0.0.1:55321/auth/v1/admin/users",data=json.dumps({"email":email,"password":password,"email_confirm":True,"user_metadata":{"role":"admin" if role!="admin" else "tutor"}}).encode(),headers={"apikey":service,"Authorization":"Bearer "+service,"Content-Type":"application/json"},method="POST")
    with opener.open(req,timeout=10) as res: uid=str(uuid.UUID(json.load(res)["id"]))
    env={k:v for k,v in os.environ.items() if not k.startswith("PG")}
    env.update(PGPASSWORD="postgres",PGCONNECT_TIMEOUT="5",PGOPTIONS="-c statement_timeout=10000")
    sql=f"begin; insert into bidu_mvp.profiles(user_id,display_name,status) values ('{uid}','Browser {label}','{status}'); insert into bidu_mvp.user_roles(user_id,role) values ('{uid}','{role}'); commit;"
    r=subprocess.run(["psql","-X","-qAt","-v","ON_ERROR_STOP=1","-h","127.0.0.1","-p","55322","-U","postgres","-d","postgres"],input=sql,text=True,capture_output=True,env=env,timeout=20)
    assert r.returncode==0,"fixture SQL failed"
    users[label]={"email":email,"password":password}
target=Path(os.environ["BIDU_LOCAL_FIXTURES"])
fd=os.open(target,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
with os.fdopen(fd,"w") as out: json.dump({"anon":anon,"users":users},out)
print("Disposable browser identities prepared.")
