# SITE.4 — Homologação operacional (proposta)
Estado: BLOQUEADO para coleta real. SITE.3.1 homologada em CI no workflow 48628435414: 61 verificações e smoke de fechamento aprovados. Não implica aprovação jurídica, merge ou implantação.

## Exercício de atendimento (somente fictício)
Usar identificadores sintéticos em ambiente isolado, nunca dados de terceiros. Casos: identidade não comprovada (nenhuma divulgação/exclusão); identidade comprovada e pedido de acesso (resposta limitada ao titular); revogação (interromper avisos); exclusão sem obrigação de conservação (excluir apenas alvo e verificar sobrevivência dos demais); conservação legal aplicável (restringir e encaminhar para decisão, não apagar); falha de operação (manter solicitação aberta e reavaliar); restauração de backup (reconciliar exclusões antes de abrir acesso). Registrar protocolo fictício, resultado, responsável e data. A execução humana e evidências privadas permanecem pendentes.

## Evidências necessárias antes da abertura
| Controle | Evidência mínima | Estado |
|---|---|---|
| Canal BIDU@gmail.com | Envio e resposta de teste sem dados pessoais | Pendente |
| Responsável e suplente | Designação privada aprovada | Pendente |
| MFA GitHub, Render, Supabase, Cloudflare e Gmail | Confirmação administrativa por conta, sem segredos ou códigos | Pendente |
| Privilégios | Revisão de membros, funções, tokens, revogação de acessos obsoletos | Pendente |
| Logs e backups | Prazo por fornecedor/plano, acesso, descarte e restauração; fonte e data | Pendente |
| Conservação legal | Decisão sobre hipóteses, segregação e compatibilidade com purge automático | Pendente |
| Atendimento | Exercício fictício e evidência privada | Pendente |
| Revisão jurídica | Aprovação expressa e riscos residuais registrados privadamente | Pendente |

## Regra de decisão
Nenhum item pendente equivale a aprovado. Se não houver evidência suficiente, manter inscrições bloqueadas. A aprovação de merge, implantação e abertura são decisões independentes. Não alterar banco remoto, não contratar serviços pagos, preservar PRs #10 e #13. Não publicar evidências individuais, capturas administrativas ou credenciais neste repositório público.

## Evidência técnica SITE.4 e SITE.4.1
Workflow [48629670236](https://github.com/jp2009ss/BIDU/actions/runs/48629670236), segunda tentativa: 70 verificações aprovadas. Workflow [48630782729](https://github.com/jp2009ss/BIDU/actions/runs/48630782729), commit 288ec661f1c8d3a7825b3b350eb35a8f5f0401c8: 77 verificações aprovadas (9 Node, 22 Deno, 15 SQL/cron, 16 Playwright, 7 concorrência/exclusão e 8 smoke público). Contador público zero antes e depois. Formulário e handler reais com adaptador REST de teste, CAPTCHA e quotas simulados, banco descartável. Não equivale a teste integral dos provedores reais.

## SITE.4.2 — Recuperação e revogação
Três asserções adicionais de falhas antes/depois do commit e recuperação sem duplicar ou sobrescrever consentimento foram aprovadas no workflow 48631845518 (80/80, incluindo 8 verificações públicas, contador zero antes/depois). Revogação não equivale automaticamente a exclusão: antes de ativar comunicações, definir um mecanismo de supressão de envios, procedimento de identidade verificada e conservação legal, e comprovar que todos os canais respeitam a revogação. Atualmente não há envio automático ativo nem mecanismo de supressão operacional homologado. Não declarar revogação aprovada somente com testes de exclusão SQL. Validar o procedimento com casos fictícios, incluindo nova inscrição voluntária, falha de operação e restauração de backup; nenhuma alteração remota autorizada.

## SITE.4.3 — Modelo experimental de revogação
Quatro verificações adicionais em transação revertida no PostgreSQL descartável: supressão da seleção de destinatário, preservação de evidência histórica, impedimento de reativação por papéis não autorizados ou cadastro duplicado e reconciliação simulada de registros restaurados com estado de revogação mais recente. Workflow 48632555451, commit ca44c933d5cc35a7937ef15c80c4eecb6086d87c: 84/84 verificações aprovadas, incluindo 4/4 do modelo e 8/8 de fechamento público; contador zero antes e depois. O modelo não é uma migração de produção, não integra provedores de mensagens, não restaura backup real e não valida identidade. Nova inscrição voluntária não remove supressão automaticamente: definir procedimento de consentimento renovado e identidade verificada, base legal e retenção mínima da lista de supressão, tratamento de exclusões e reconciliação de backups antes de qualquer abertura. Nenhum envio, implantação, merge ou alteração remota autorizado.

## Renovação de consentimento — procedimento proposto
1. Receber solicitação voluntária por canal validado, sem reativar a supressão existente.
2. Verificar controle do contato e identidade de modo proporcional; não considerar cadastro duplicado prova suficiente. Não enviar publicidade para confirmar identidade.
3. Apresentar finalidade, canais opcionais e versão vigente do consentimento; colher manifestação afirmativa específica. Registrar novo evento, sem sobrescrever a evidência anterior.
4. Operador autorizado verifica que o evento é posterior à última revogação e pertence ao mesmo titular e finalidade; se houver dúvida, falha, revogação posterior ou obrigação de conservação conflitante, manter supressão.
5. Reconciliar eventos após restauração antes de selecionar destinatários; em caso de estado incompleto, bloquear comunicações. Validar todos os canais antes de ativá-los.
6. Documentar evidência mínima em local privado. Base legal, prazo de retenção dos eventos, procedimento de identidade, controle de concorrência e implementação de produção exigem aprovação e testes próprios. Não ativar envios nesta PR.

## Decisão de passagem SITE.4 para SITE.5
Homologação técnica do escopo atual: aprovada no commit ca44c93. Homologação operacional: pendente. Antes de qualquer abertura, comprovar canal de atendimento, responsáveis, MFA e privilégios, fornecedores e transferências, backups/logs, conservação legal e revisão jurídica. A autorização de merge, implantação e abertura deve ser expressa e separada. Manter bloqueio público.
