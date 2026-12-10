# BIDU — banco local M2.3 (homologação em andamento)
Base: PR #4; PR #5 é independente da main. Proibido link, db push, reset --linked, deploy ou uso de dados/credenciais remotos.
## Migration reproduzível
A migration 20261210011939_mvp_schema.sql foi gerada pela CLI no run 48447413601 (commit 399391b, 15/15 pgTAP aprovados). O conteúdo foi reconstruído pela concatenação exata dos três arquivos de origem daquele commit, incluindo begin/commit, conforme script usado no run. O script prepare-migrations.sh agora verifica igualdade byte a byte; não cria timestamp variável. Próximas mudanças devem usar migrations incrementais. A execução da cópia versionada está pendente de confirmação no novo run.
## Execução exclusivamente local
Em mvp/, verificar supabase --version, ausência de supabase/.temp/project-ref e portas locais. Rodar bash prepare-migrations.sh; supabase start; supabase migration list --local; supabase test db; python3 test-concurrency.py; supabase stop --no-backup. O teste de concorrência exige banco descartável recém-criado e psql; deixa fixtures adicionais para descarte. Não apontar para banco remoto. Seed sem senhas reais.
## CI
Runner Ubuntu, Supabase CLI 2.39.2, PR interna, paths restritos, timeout 12 min, cancelamento de runs obsoletos, contents:read. Uma inicialização, pgTAP e duas sessões reais via psql loopback, limpeza sempre. Sem contratação de serviços; franquia restante não verificada.
## Escopo e limites
15 testes estruturais anteriores; suíte adicional de comportamento (SQL role e claims sintéticos, não login HTTP), isolamento, RPC, idempotência, integridade, auditoria e revogação. Duas corridas reais: aceites concorrentes e retry de criação. Ainda falta validar resultado deste commit, ampliar matriz de concorrência (papéis cruzados, slot/revogação versus aceite, início simultâneo), casos temporais de no_show/interrupted, HTTP/Auth real, advisors e fluxos de privacidade/descoberta/suporte ainda fechados. Nenhuma aprovação de produção.
