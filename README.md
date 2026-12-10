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
O site no Render está em validação: usar somente dados fictícios. Não abrir comercialmente antes de confirmar controlador, contato, retenção, transferência internacional e revisão jurídica. Aplicar supabase/waitlist-hardening.sql após as duas migrações anteriores. Versão de consentimento v3 mantém registros v2 sem reescrever histórico. Na v4, a quota de escrita era consumida antes de verificar Turnstile; na v5, a quota de verificação é separada da quota de escrita. Não constitui proteção DDoS. Não habilitar Meta Pixel sem gestão de revogação e revisão de privacidade.

## Retenção do piloto
Após as migrações anteriores, aplicar `supabase/waitlist-retention.sql` exclusivamente ao banco BIDU. A tarefa `bidu-waitlist-retention` usa pg_cron e executa diariamente às 06:00 UTC (03:00 Brasília), excluindo cadastros com created_at <= now() - interval '180 days'. Prazo proposto para o piloto, sujeito à aprovação do controlador antes da abertura real. A função é SECURITY INVOKER, no schema privado bidu_private, sem EXECUTE para anon/authenticated/service_role; o job roda como postgres. Verificar status em cron.job e cron.job_run_details. Teste reversível em `supabase/waitlist-retention-test.sql`, somente em banco de teste ou piloto vazio, sem registros reais. Solicitações de titulares: receber em BIDU@gmail.com, verificar identidade de forma proporcional, verificar hipóteses legais de conservação, excluir manualmente por identificador específico via administrador e registrar apenas evidência mínima sem dados pessoais desnecessários. Não exportar dados nem restaurar cadastros eliminados indevidamente; definir tratamento de backups e logs dos provedores e exceções legais antes da abertura. O agendamento pode não rodar se o projeto gratuito estiver pausado; verificar histórico após a primeira execução e após retomadas. Para suspender a rotina use cron.unschedule('bidu-waitlist-retention') como administrador; isso não restaura registros eliminados.

## Otimização da API (v5)
Aplicar `supabase/waitlist-api-optimization.sql` antes de publicar a função atualizada. Quotas globais: 60 verificações Turnstile/minuto e 20 tentativas de gravação/minuto após CAPTCHA válido; a quota read antiga permanece para compatibilidade com v4. O contador agregado é consultado por RPC de leitura, com cache de 15 segundos por instância e coalescência de chamadas simultâneas. Após cadastro aceito, invalida-se o cache local; outras instâncias podem mostrar valor defasado por até 15 segundos. Não armazenamos IP nem tokens para o rate limit. Requisições ainda consomem invocações Edge; cache não reduz a cobrança por invocação. A quota global de verificação pode ser esgotada sob abuso e não constitui proteção DDoS. Monitorar e manter piloto restrito a dados fictícios.

## Smoke de produção (somente leitura)
O CI da PR #2 executa 20 GET sequenciais e 20 GET em 4 grupos de 5 concorrentes contra a função BIDU publicada. Sem credenciais, sem cadastros, sem retries; timeout de 5 s por chamada. Mede latência observada pelo runner, não latência exclusiva do banco, e valida HTTP 200, CORS e resposta agregada. p95 usa nearest rank. Não é teste de capacidade nem benchmark comparativo com v4; a API ativa pode diferir do código da PR. O smoke falha se qualquer resposta for inválida. Custo máximo de 40 invocações por execução. Checkout v5 fixado por SHA e sem persistir credenciais.

## Governança e lançamento
Documentação operacional em [docs/LGPD.md](docs/LGPD.md), [inventário](docs/REGISTRO-TRATAMENTO.md), [retenção](docs/RETENCAO.md), [incidentes](docs/INCIDENTES.md), [fornecedores](docs/OPERADORES.md), [direitos](docs/DIREITOS-TITULAR.md) e [checklist de lançamento](docs/CHECKLIST-LANCAMENTO.md). Minutas sem aprovação jurídica. A versão de consentimento v3 e seu escopo permanecem inalterados nesta revisão documental. Não publicar dados reais nem evidências privadas no Git. O aviso do piloto não impede tecnicamente submissões reais: resolver antes de abertura pública. Merge não autoriza coleta real.

## Modo piloto seguro (v6)
Por padrão todo POST é rejeitado com HTTP 403 pilot_closed antes de ler o corpo, chamar Turnstile ou consultar quotas/banco. Apenas o valor exato production em BIDU_WAITLIST_MODE permite o fluxo normal; ausência ou valor inválido bloqueia. GET agregado continua disponível. Frontend permanece fechado com registrationEnabled:false e formulário inerte. Para lançar, obter aprovação explícita do controlador, cumprir checklist, atualizar documentação pública e consentimento se necessário, configurar backend e frontend conjuntamente e repetir regressão. Não alterar o modo sem autorização. Este bloqueio impede persistência de cadastros pela API, não impede que terceiros enviem pacotes à infraestrutura ou que provedores processem metadados técnicos. Não divulgar segredos. Verificar resposta real POST com corpo vazio e GET agregado após deploy v6.

## Validação HTTP do piloto publicado
O CI da PR #2 executa `node tests/waitlist-pilot-smoke.mjs` contra o endpoint BIDU, sem credenciais, tokens ou dados pessoais. Exige contador zero antes e depois, POST vazio/JSON vazio/JSON inválido com 403 pilot_closed, origem externa/ausente com 403 forbidden, preflight 204 e cabeçalhos CORS/no-store esperados. A espera de 16 segundos supera o TTL local de 15 segundos; o contador público não substitui a conferência direta do banco. O teste consome 8 requisições adicionais e roda somente na PR #2 de origem interna. Remover ou adaptar explicitamente após autorização formal de lançamento; não executar a abertura automaticamente.
