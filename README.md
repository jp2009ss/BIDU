# Bidu

Plataforma de passeios para pets com acompanhamento ao vivo. O Bidu conecta tutores a cuidadores treinados, garantindo segurança e transparência durante todo o trajeto.

## Funcionalidades
- **Rastreio em tempo real:** Acompanhe o passeio do seu pet no mapa, do início ao fim.
- **Cuidadores verificados:** Profissionais treinados e avaliados.
- **Lista de espera:** Gerenciamento de interessados para o lançamento.
- **Interface responsiva:** Otimizado para desktop e mobile.

## Tecnologias
- HTML5 / CSS3
- JavaScript (Vanilla)
- SVG Animations (Map route & Tracking)


## Lista de espera — implantação (bloqueada até configuração)
- Criar projeto Supabase dedicado ao BIDU no plano gratuito, se houver capacidade. Nunca utilizar o banco da calculadora.
- Aplicar `supabase/waitlist-schema.sql` no SQL Editor do projeto novo. Verificar RLS e revogação de SELECT/INSERT para anon/authenticated.
- Implantar `supabase/functions/waitlist/index.ts` como Edge Function pública (JWT verification desativada apenas nesta função). Configurar BIDU_ALLOWED_ORIGINS com origens exatas do frontend, separadas por vírgula. As credenciais de serviço permanecem exclusivamente no servidor.
- Antes de habilitar o endpoint público, implementar proteção anti-bot/rate limiting no servidor e validar política de retenção, identificação empresarial e contatos oficiais. CORS não protege contra bots.
- Preencher waitlist-config.js com URL HTTPS da função e WhatsApp oficial opcional. Sem endpoint, formulário permanece indisponível.
- Testar cadastro válido, consentimento ausente, telefone inválido, e-mail duplicado, falha de rede, contador, RLS e origem rejeitada. Duplicatas retornam resposta genérica idempotente e não sobrescrevem dados.
- Não há Pixel de conversão nesta etapa; reintroduzir após decidir estratégia que não exponha duplicidade.

## Proteção anti-bot
Aplicar supabase/waitlist-rate-limit.sql após o schema inicial. Limite global atômico por minuto: 20 POST e 120 GET, sem guardar IP. Pode bloquear usuários legítimos sob abuso; não é proteção DDoS. Criar widget Cloudflare Turnstile gratuito, restringir hostname, adicionar chave pública em waitlist-config.js e segredo BIDU_TURNSTILE_SECRET exclusivamente nas Edge Function Secrets. Configurar BIDU_ALLOWED_ORIGINS com origens exatas. Sem segredo ou origem, a função falha fechada. Não habilitar frontend antes de testes HTTP e revisão jurídica.

## Revisão final (piloto)
O site no Render está em validação: usar somente dados fictícios. Não abrir comercialmente antes de confirmar controlador, contato, retenção, transferência internacional e revisão jurídica. Aplicar supabase/waitlist-hardening.sql após as duas migrações anteriores. Versão de consentimento v3 mantém registros v2 sem reescrever histórico. Limite global de escrita é consumido apenas após validação sintática e presença de token, antes de verificar Turnstile; ainda pode ser esgotado por tokens falsos. Não constitui proteção DDoS. Não habilitar Meta Pixel sem gestão de revogação e revisão de privacidade.
