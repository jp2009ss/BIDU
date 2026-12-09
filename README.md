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
