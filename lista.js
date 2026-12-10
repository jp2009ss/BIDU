// Captura de interessados: nenhuma informação pessoal é persistida no navegador.
(() => {
  const config = window.BIDU_WAITLIST || {};
  const $ = id => document.getElementById(id);
  const form = $("leadForm"), submit = $("submitWhatsapp"), status = $("formStatus");
  const endpoint = config.endpoint || "";
  const configured = endpoint === "https://osukasuaygeqkxehmcux.supabase.co/functions/v1/waitlist";
  const registrationEnabled = config.registrationEnabled === true && configured && Boolean(config.turnstileSiteKey);
  if (registrationEnabled) {
    $("openFormBtn").disabled = false; $("openFormBtn").textContent = "Garantir meu lugar na lista";
    $("introCopy").textContent = "Cadastre-se para receber avisos sobre o lançamento do Bidu.";
    $("availabilityStatus").textContent = "Inscrições abertas.";
    form.inert = false;
  }
  const params = new URLSearchParams(location.search);
  const tag = value => /^[a-zA-Z0-9_-]{1,100}$/.test(value || "") ? value : "";
  try { localStorage.removeItem("lastLead"); } catch {}
  let busy = false, ready = false, widget, loadingCaptcha = false, countBusy = false, completed = false;
  submit.disabled = true;
  async function request(method, data) {
    if (!configured || (method === "POST" && !registrationEnabled)) throw new Error("Lista temporariamente indisponível.");
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 35000);
    try {
      const response = await fetch(endpoint, {
        method, headers: data ? {"Content-Type":"application/json"} : {}, cache:"no-store",
        credentials:"omit", redirect:"error", signal:controller.signal,
        ...(data ? {body:JSON.stringify(data)} : {})
      });
      if (response.status === 429) throw new Error("Muitas tentativas. Aguarde um minuto e tente novamente.");
      if (response.status === 403) throw new Error("Inscrições temporariamente indisponíveis.");
      if (response.status === 400) throw new Error("Confira os dados e refaça a verificação de segurança.");
      if (!response.ok) throw new Error("Não foi possível confirmar o cadastro. Tente novamente.");
      return await response.json();
    } finally { clearTimeout(timer); }
  }
  async function refreshCount() {
    if (countBusy) return;
    countBusy = true; $("retryCount").disabled = true;
    try {
      const {count} = await request("GET");
      if (!Number.isSafeInteger(count) || count < 0) throw new Error("Contador indisponível");
      $("n").textContent = count.toLocaleString("pt-BR");
      $("srn").textContent = count + " pessoas na lista";
      $("first").hidden = count !== 0;
      const pct = Math.min(100,count / 200 * 100) + "%";
      $("mk").style.left = pct; $("done").style.width = pct;
    } catch {
      $("n").textContent = "—"; $("srn").textContent = "Contador indisponível";
      $("first").hidden = true; $("mk").style.left = "0%"; $("done").style.width = "0%";
    } finally { countBusy = false; $("retryCount").disabled = false; }
  }
  $("retryCount").addEventListener("click", refreshCount);
  $("openFormBtn").addEventListener("click", () => {
    if (!registrationEnabled || !configured || completed) return;
    $("intro-view").hidden = true; $("form-section").hidden = false;
    $("nome").focus(); loadCaptcha();
  });
  $("backBtn").addEventListener("click", () => {
    if (busy) return;
    form.reset(); resetCaptcha(); status.textContent = "";
    $("form-section").hidden = true; $("intro-view").hidden = false;
    $("openFormBtn").focus();
  });
  function captchaError() {
    ready = false; submit.disabled = true; loadingCaptcha = false;
    status.textContent = "Verificação indisponível. Tente novamente.";
    $("retryCaptcha").hidden = false;
  }
  function resetCaptcha() {
    ready = false; submit.disabled = true;
    if (widget !== undefined) {
      try { window.turnstile.reset(widget); } catch { captchaError(); }
    }
  }
  function renderCaptcha() {
    try {
      widget = window.turnstile.render("#captcha", {
        sitekey:config.turnstileSiteKey, action:"waitlist", size:"flexible",
        callback:()=>{ready=true;submit.disabled=busy||completed;$("retryCaptcha").hidden=true;},
        "expired-callback":()=>{ready=false;submit.disabled=true;$("retryCaptcha").hidden=false;},
        "error-callback":captchaError,
        "timeout-callback":captchaError
      });
      loadingCaptcha = false;
    } catch { widget=undefined; captchaError(); }
  }
  function loadCaptcha() {
    if (!registrationEnabled || !configured || completed || loadingCaptcha) return;
    $("retryCaptcha").hidden = true;
    if (widget !== undefined) { resetCaptcha(); return; }
    if (window.turnstile?.render) { renderCaptcha(); return; }
    loadingCaptcha = true;
    const script=document.createElement("script");
    script.id="turnstile-loader";
    script.src="https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit";
    script.onload=()=>{script.remove();renderCaptcha();};
    script.onerror=()=>{script.remove();captchaError();};
    document.head.append(script);
  }
  $("retryCaptcha").addEventListener("click",()=>{if(!busy)loadCaptcha();});
  form.addEventListener("submit", async event => {
    event.preventDefault();
    if (!registrationEnabled || busy || completed || !configured || !ready || !form.reportValidity()) return;
    let token = "";
    try { token = widget === undefined ? "" : window.turnstile.getResponse(widget); } catch { captchaError(); return; }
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
    busy = true; submit.disabled = true; $("backBtn").disabled = true; status.textContent = "Enviando...";
    try {
      const result = await request("POST",data);
      if (result.accepted !== true) throw new Error("Resposta inválida");
      completed = true; form.reset(); form.hidden = true;
      $("successMessage").hidden = false;
      $("successMessage").setAttribute("tabindex","-1");
      $("successMessage").focus();
      if (/^55[1-9][0-9]{9,10}$/.test(config.whatsapp || "")) {
        $("waLink").href = "https://wa.me/" + config.whatsapp;
        $("waLink").hidden = false;
      }
      void refreshCount();
    } catch (error) {
      status.textContent = error instanceof Error && error.name !== "AbortError" && error.name !== "TypeError" ? error.message : "Não foi possível confirmar o cadastro. Tente novamente.";
    } finally {
      ready = false; busy = false; submit.disabled = true; $("backBtn").disabled = false;
      if (!completed) resetCaptcha();
    }
  });
  if (configured) refreshCount();
})();
