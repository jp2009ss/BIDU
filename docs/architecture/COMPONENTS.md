# Componentes e ambientes
```mermaid
flowchart TD
  U[Tutor / Cuidador / Admin] --> APP[React web]
  APP --> AUTH[Supabase Auth local]
  APP --> API[Data API + RLS]
  APP --> RPC[RPC transacional]
  API --> DB[(PostgreSQL)]
  RPC --> DB
  APP -. integração futura .-> EDGE[Edge Functions]
  EDGE --> DB
```
Auth fornece identidade; Data API e RPC verificam autorização independentemente. Edge não é necessária para CRUD. Nenhuma chave privilegiada no bundle ou logs. Não confiar em user_metadata, parâmetros de ator ou proteção apenas de rota.
## Fronteiras
- app/src/features/auth: sessão e roteamento; tutor/pets: perfil e animais; caregiver: perfil, revisão e agenda; walks: agendamento e transições; admin: operações restritas; lib: cliente e tipos; components: UI compartilhada.
- mvp/supabase/migrations, tests e seed local: esquema, grants, RLS, testes; tipos gerados do schema. Módulo MVP separado do código waitlist; nenhum vínculo entre leads e auth.users.
- Schema bidu_mvp para tabelas operacionais; bidu_mvp_private para helpers internos e auditoria (não exposto; distinto do bidu_private da retenção waitlist); API local expõe bidu_mvp somente após grants e RLS. Exposição remota proibida nesta etapa. RPC expostas pela Data API somente com EXECUTE para authenticated e autorização interna; nenhuma RPC MVP para anon.
## Ambientes
Local: Supabase CLI/Docker com URL local, seed sintético, e-mail capturado localmente; sem segredos remotos. CI: ambiente efêmero, sem credenciais de produção. Produção: site estático atual e API v6 permanecem intocados, cadastro bloqueado; não incluir MVP no build atual. No futuro, hospedagem no mesmo serviço apenas após plano de rotas, custos, teste e autorização.
## Segurança operacional
MFA para administradores antes da produção; não confiar em metadados editáveis. Logs mínimos sem tokens, e-mail, localização ou corpo de requisição. CSP e políticas de cache para futura SPA; nenhum dado pessoal persistido em cache de aplicação. Política de sessão e armazenamento de token a validar em M2.4.

## Limite de ambiente
Migrations e configuração do MVP em diretório dedicado mvp/supabase/ (incluindo config.toml, migrations, tests e seed), para não confundir scripts legados da waitlist. Comandos CLI executados exclusivamente nesse workspace local, sem link remoto; verificar destino local antes de reset/migration. CI sem acesso a segredos de produção. Auth local com signup público desabilitado; provisionamento de identidades e perfis/papéis por seed/administrador local, jamais trigger que confie em metadados do usuário. Não depender de role ou status presente no JWT para autorização. 
