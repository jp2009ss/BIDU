# Retenção e descarte

Revisão: 09/12/2026. **Minuta operacional para piloto com dados fictícios; aprovação do controlador pendente.** Não inserir dados pessoais, segredos, contratos privados ou evidências de incidentes neste repositório público.

## Matriz
| Conjunto | Regra | Situação |
|---|---|---|
| Cadastro e consentimento no PostgreSQL | 180 dias da criação; exclusão antecipada quando cabível | Implementada no piloto; aprovação formal pendente |
| Quotas | Três buckets globais, sem IP; janela de um minuto, linha reutilizada | Implementada |
| Logs e backups dos provedores | Confirmar prazo, acesso e eliminação contratual | Pendente |
| Solicitações de titulares | Apenas evidência mínima; prazo a justificar e aprovar | Pendente |
| Incidentes | Registro restrito por pelo menos cinco anos conforme Resolução 15/2024 | Procedimento proposto |

## Rotina
Cron bidu-waitlist-retention às 06:00 UTC (03:00 Brasília), elimina registros com created_at <= now() - interval '180 days'. Conferir cron.job e cron.job_run_details após execução e retomada do projeto. Se falhar, identificar causa, validar seleção e executar correção autorizada sem excluir dados fora do escopo. Não alterar data de criação para prorrogar retenção. Não criar cópia desnecessária. Antes de dados reais, definir segregação de registros sujeitos a conservação legal: a rotina atual não implementa legal hold; suspender a exclusão automática se necessário até tratamento apropriado. Após restauração de backup, reconciliar exclusões antes de reabrir acesso. Nenhuma promessa de eliminação imediata em backups/logs.

Referência: [LGPD, arts. 15 e 16](https://planalto.gov.br/ccivil_03/_ato2015-2018/2018/lei/l13709compilado.htm).

## Decisão SITE.3
180 dias aprovados pelo controlador em 10/12/2026. Não modificar a rotina remota nesta PR. Permanecem pendentes as exceções legais, retenção de logs/backups e comprovação operacional; não abrir coleta real antes de resolvê-las.
