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

## Implementação da PR 15 em homologação

Para o esquema proposto, a ordem é schema, hardening, privacy-v4, rate-limit, retention, api-optimization, collection-gate, registration e lifecycle. A última migração exige proprietário administrativo confiável e cria dois papéis de grupo sem login ou membros. Aplicar somente em banco descartável nesta PR. A API proposta depende da nova RPC. O gate continua fechado e o banco inicia sem permissão para selecionar destinatários.

O controlador identifica o titular por canal privado. O operador usa parâmetros vinculados na chamada a `bidu_private.withdraw`, com a disposição `revoked` ou `deleted`. Cadastro, supressão e eliminação se serializam na mesma transação. Em falha de serialização, repetir a transação inteira. O identificador de supressão é derivado do e-mail normalizado com segredo aleatório da campanha. É dado pseudonimizado e requer controle de acesso. Os grupos de comunicação e privacidade recebem apenas execução das respectivas funções. Os papéis da API perdem leitura e escrita direta sobre cadastros.

Havendo fundamento documentado, chamar `hold_evidence` antes da eliminação, na mesma transação da disposição quando aplicável. Informar referência privada à justificativa, próxima revisão e término absoluto. O acervo separado guarda somente identificador pseudonimizado, versão e instante originais do consentimento e decisão. A operação remove imediatamente o contato da lista. `review_evidence` permite registrar revisão dentro do prazo original. Na falta de revisão, a próxima purga elimina a evidência. A rotina diária também elimina cadastros ao completar 180 dias. A seleção de destinatários aplica esse corte entre execuções do cron. Verificar diariamente execução e atrasos.

**Decisões propostas que exigem aprovação.** A minuta limita a campanha v4 a 180 dias a partir da instalação e conserva a supressão por 180 dias desde seu registro, ou enquanto houver evidência excepcional vinculada. O prazo da lista já foi aprovado. Os prazos adicionais da campanha, da supressão, as bases legais, o conteúdo da prova, os responsáveis pela revisão e a regra de renovação ainda dependem do controlador e do jurídico. O limite de campanha impede que o descarte de um marcador reabra a mesma campanha para um duplicado. Uma nova campanha exige decisão expressa sobre consentimento e migração. Validar também eventual prova de texto/política fora do banco e a suficiência desse conjunto mínimo.

## Recuperação em quarentena

1. Isolar a instância restaurada antes de iniciar clientes, cron, API ou mensageria. Cercar a origem e drenar transações e pedidos de titulares até o ponto de corte. Um clone físico ou backup anterior à migração exige isolamento externo e instalação do esquema atual antes de expor qualquer serviço. A recuperação suportada pelo script é lógica, em alvo exclusivo.
2. Manter a trilha `bidu_history` em custódia independente do backup cadastral. Obter da fonte autoritativa atual, no mesmo snapshot estável, o arquivo custom de `pg_dump --data-only --schema=bidu_history` e o resultado hexadecimal de `bidu_private.history_digest()`. Manter o checkpoint autenticado, com origem, instante e cadeia de custódia independentes. Verificar que cobre todos os pedidos até o corte. Um hash calculado do próprio backup antigo não atesta atualidade. Criptografar os artefatos e restringir acesso, inclusive ao segredo da campanha. Na falta da fonte ou de prova de atualidade, manter o alvo isolado.
3. Executar `supabase/waitlist-recover.sh ARQUIVO CHECKPOINT` no alvo em quarentena, com PGDATABASE explícito e autenticação privada via libpq. O script confirma o fechamento em transação própria. A segunda transação importa o histórico, verifica o checkpoint, remove linhas vencidas ou suprimidas e só então permite a seleção de destinatários. Erro ou interrupção exige manter a quarentena e repetir. A inscrição continua fechada. Inicialização limpa também exige origem atestada para o checkpoint inicial.
4. Conferir totais agregados, purga e cron, reconciliar filas posteriores ao corte e invalidar caches, listas exportadas e mensagens pendentes antes de entregar o alvo. Toda comunicação deve consultar `bidu_private.recipients()` sob transação até o despacho. A integração com um futuro provedor e a exclusão de suas filas exigem validação operacional. Uma reinicialização do PostgreSQL invalida a permissão local e exige nova reconciliação.
5. Antes de dados reais, designar custodiante, configurar e testar captura contínua/durável da trilha, atestação de completude, expiração das cópias, RPO/RTO, alertas e permissões. A custódia externa não foi provisionada. Desativar logs de corpos, parâmetros, comandos contendo identificadores e detalhes de erros nas camadas API, PostgreSQL, auditoria e provedor. Registrar apenas resultado, instante, identificador técnico e contagens agregadas. Validar essa configuração com o controlador.
