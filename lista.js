// Captura de interessados: nenhuma informação pessoal é persistida no navegador.
(() => {
  const config = window.BIDU_WAITLIST || {};
  const $ = id => document.getElementById(id);
  const form = $("leadForm"), submit = $("submitWhatsapp"), status = $("formStatus");
  const endpoint = config.endpoint || "";
  const configured = Boolean(config.turnstileSiteKey) && /^https:\/\/[a-z0-9-]+\.supabase\.co\/functions\/v1\/waitlist$/.test(endpoint);
  const registrationEnabled = config.registrationEnabled === true;
  if (registrationEnabled) { $("openFormBtn").disabled = false; $("openFormBtn").textContent = "Garantir meu lugar na lista"; $("form-section").hidden = false; form.inert = false; }
  const params = new URLSearchParams(location.search);
  const tag = value => /^[a-zA-Z0-9_-]{1,100}$/.test(value || "") ? value : "";
  try { localStorage.removeItem("lastLead"); } catch {}
  async function request(method, data) {
    if (!configured || (method === "POST" && !registrationEnabled)) throw new Error("Lista temporariamente indisponível.");
    const response = await fetch(endpoint, {
      method, headers: data ? {"Content-Type":"application/json"} : {}, cache:"no-store",
      signal: AbortSignal.timeout(22000),
      ...(data ? {body:JSON.stringify(data)} : {})
    });
    if (response.status === 429) throw new Error("Muitas tentativas. Aguarde um minuto e tente novamente.");
    if (!response.ok) throw new Error("Não foi possível confirmar o cadastro. Tente novamente.");
    return response.json();
  }
  async function refreshCount() {
    try {
      const {count} = await request("GET");
      if (!Number.isSafeInteger(count) || count < 0) throw new Error("Contador indisponível");
      $("n").textContent = count.toLocaleString("pt-BR");
      $("srn").textContent = count + " pessoas na lista";
      $("first").hidden = count !== 0;
      const pct = Math.min(100,count / 200 * 100) + "%";
      $("mk").style.left = pct; $("done").style.width = pct;
    } catch { $("n").textContent = "—"; $("srn").textContent = "Contador indisponível"; $("first").hidden = true; }
  }
  $("openFormBtn").addEventListener("click", () => {
    if (!registrationEnabled || !configured) return;
    $("intro-view").style.display = "none";
    $("form-section").style.display = "block";
    $("nome").focus();
    loadCaptcha();
    if (!configured) status.textContent = "A lista de espera ainda não está disponível.";
  });
  $("backBtn").addEventListener("click", () => {
    $("form-section").style.display = "none";
    $("intro-view").style.display = "block";
    $("openFormBtn").focus();
  });
  let widget;
  let ready = false;
  function loadCaptcha() {
    if (!registrationEnabled || !configured || widget !== undefined || document.getElementById("turnstile-loader")) return;
    const script=document.createElement("script");
    script.id="turnstile-loader";
    script.src="https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit";
    script.onload=()=>{widget=window.turnstile.render("#captcha",{sitekey:config.turnstileSiteKey,action:"waitlist",callback:()=>{ready=true;submit.disabled=busy;},"expired-callback":()=>{ready=false;submit.disabled=true;},"error-callback":()=>{ready=false;submit.disabled=true;status.textContent="Verificação indisponível. Recarregue a página.";}});};
    script.onerror=()=>{script.remove();status.textContent="Verificação indisponível. Volte e tente novamente.";};
    document.head.append(script);
  }
  submit.disabled = true;
  let busy = false;
  form.addEventListener("submit", async event => {
    event.preventDefault();
    if (!registrationEnabled || busy || !configured || !ready || !form.reportValidity()) return;
    const token = widget === undefined ? "" : window.turnstile.getResponse(widget);
    if (!token) { status.textContent="Conclua a verificação de segurança."; return; }
    const f = new FormData(form);
    const data = {
      captcha: token,
      nome: String(f.get("nome")).trim(),
      whatsapp: String(f.get("whatsapp")).replace(/\D/g,""),
      email: String(f.get("email")).trim().toLowerCase(),
      perfil: f.get("perfil"), consent: f.get("consent") === "on",
      source: tag(params.get("utm_source")) || "direto",
      campaign: tag(params.get("utm_campaign"))
    };
    if (data.nome.length < 2 || !/^(?:55)?[1-9][0-9][0-9]{8,9}$/.test(data.whatsapp)) {
      status.textContent = "Confira seu nome e telefone com DDD."; return;
    }
    busy = true; submit.disabled = true; status.textContent = "Enviando...";
    try {
      const result = await request("POST",data);
      if (result.accepted !== true) throw new Error("Resposta inválida");
      form.reset(); form.hidden = true;
      $("successMessage").hidden = false;
      $("successMessage").setAttribute("tabindex","-1");
      $("successMessage").focus();
      if (/^55[1-9][0-9]{9,10}$/.test(config.whatsapp || "")) {
        $("waLink").href = "https://wa.me/" + config.whatsapp;
        $("waLink").hidden = false;
      }
      refreshCount();
    } catch (error) { status.textContent = error instanceof Error ? error.message : "Não foi possível confirmar o cadastro. Tente novamente."; }
    finally { ready = false; busy = false; submit.disabled = true; if (widget !== undefined) window.turnstile.reset(widget); }
  });
  if (configured) refreshCount();
})();
