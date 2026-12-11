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

test("opening requires configured project and explicit opt-in",()=>{assert.match(js,/config\.registrationEnabled === true && configured/);assert.match(js,/endpoint === "https:\/\/osukasuaygeqkxehmcux\.supabase\.co/);assert.match(fs.readFileSync("waitlist-config.js","utf8"),/registrationEnabled: false/);});
test("homepage links work without scripts",()=>{const home=fs.readFileSync("index.html","utf8");assert.doesNotMatch(home,/href="#lista" data-waitlist/);assert.match(home,/href="lista.html" data-waitlist/);assert.match(home,/id="listaBtn" data-waitlist href="lista.html"/);});
test("retry controls and narrow screen styling exist",()=>{assert.match(html,/id="retryCaptcha" hidden/);assert.match(html,/id="retryCount"/);assert.match(fs.readFileSync("lista.css","utf8"),/@media \(max-width:480px\)/);});

test("privacy v4 optional phone and no attribution",()=>{assert.doesNotMatch(html,/name="whatsapp"[^>]*\brequired\b/);assert.doesNotMatch(js,/utm_source|utm_campaign/);assert.match(js,/consent_version: "waitlist-v4"/);const upgrade=fs.readFileSync("supabase/waitlist-privacy-v4.sql","utf8");assert.match(upgrade,/alter column whatsapp drop not null/);assert.match(upgrade,/source = '' and campaign = ''/);assert.match(fs.readFileSync("supabase/waitlist-retention.sql","utf8"),/interval '180 days'/);});
