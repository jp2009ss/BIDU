const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const js = fs.readFileSync("lista.js","utf8");
const html = fs.readFileSync("lista.html","utf8");
const sql = fs.readFileSync("supabase/waitlist-schema.sql","utf8");
test("no local personal data writes or automatic WhatsApp",()=>{assert.doesNotMatch(js,/localStorage\.setItem|window\.open/);assert.match(js,/localStorage\.removeItem\("lastLead"\)/);});
test("fail closed without endpoint",()=>{assert.match(js,/submit\.disabled = true/);assert.match(html,/id="submitWhatsapp" disabled/);assert.match(js,/result\.accepted !== true/);});
test("private table and unique email",()=>{assert.match(sql,/enable row level security/);assert.match(sql,/revoke all.*anon, authenticated/);assert.match(sql,/email text not null unique/);});

test("captcha readiness and public endpoint",()=>{assert.match(js,/!ready/);assert.match(js,/captcha: token/);assert.match(html,/https:\/\/challenges\.cloudflare\.com/);});

test("pilot frontend defaults to disabled and protects programmatic submit",()=>{assert.match(html,/id="openFormBtn" disabled/);assert.match(html,/id="leadForm"[^>]* inert/);assert.match(js,/config\.registrationEnabled === true/);assert.match(js,/if \(!registrationEnabled \|\| busy/);});
