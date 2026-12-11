# SITE.5.2 — Política operacional de backup e recuperação
Estado: política operacional aprovada, infraestrutura ainda não implantada; inscrições bloqueadas. Não executar operações reais sem autorização específica.

## Evidência
Workflow [48634290008](https://github.com/jp2009ss/BIDU/actions/runs/48634290008), commit 884871a0b517aaa18016e2b5e16974b02bf50521: 90/90 verificações, incluindo 6/6 de backup e 8/8 de segurança pública. Dump e restauração reais em PostgreSQL descartável, criptografia autenticada AES-256-GCM, rejeição de adulteração/chave incorreta, comparação de registros e amostra de privilégios, reconciliação de eventos sintéticos e descarte experimental. Não comprova restauração integral do Supabase, custódia real de chaves ou continuidade operacional.

## Decisões operacionais aprovadas pelo controlador
- Frequência diária; objetivo de perda máxima de dados (RPO) de 24 horas e objetivo de recuperação (RTO) de 4 horas, ainda não medidos.
- Retenção operacional de backups de 7 dias. Retenção de inscrições de 180 dias permanece distinta.
- Armazenamento em dispositivo existente, privado, criptografado, com cópia independente quando disponível; nunca GitHub, artefatos CI, logs públicos ou compartilhamento aberto. Custo adicional aprovado de R$ 0; capacidade e disponibilidade não comprovadas.
- Usar ferramenta de backup suportada, conta com privilégio mínimo suficiente e conexão protegida. Não incluir segredos de aplicação nem dados desnecessários. Validar cobertura de esquema, funções, privilégios, cron e dependências.
- Criptografia AES-256-GCM. Rotação preventiva a cada 90 dias e emergencial em caso de comprometimento. Chave de 256 bits protegida separadamente dos arquivos; custodiante e suplente designados, acesso controlado, recuperação e rotação documentadas. Nunca registrar chave no GitHub, terminal compartilhado ou logs. O teste usa chave efêmera e não constitui ferramenta operacional.
- Testar recuperação mensalmente em ambiente isolado; registrar apenas data, resultado, duração, integridade e responsável em registro privado.

## Procedimento de recuperação
1. Autorizar incidente e isolar destino; impedir envio, acesso público e gravação concorrente.
2. Selecionar backup íntegro, conferir idade, versão, escopo e disponibilidade de chave; autenticar antes de restaurar.
3. Restaurar em ambiente descartável compatível; validar contagem, integridade, esquema, constraints, RLS, grants, funções, cron e ausência de segredos expostos.
4. Reconciliar exclusões, revogações e registros vencidos com evidência posterior ao snapshot; sem histórico confiável, manter bloqueio. Não reativar consentimento por restauração.
5. Medir RPO/RTO efetivos; registrar divergências, verificar descarte das cópias temporárias e obter autorização independente antes de qualquer restauração real ou reabertura.
6. Excluir backups vencidos conforme política aprovada e verificar o descarte de todas as cópias. Remoção de arquivo não comprova apagamento físico seguro.

## Pendências
Bitwarden foi retirado do planejamento. A escolha da custódia definitiva continua pendente. Designar custodiante e suplente, confirmar dispositivo e espaço, testar recuperação de chave e cópia independente, aprovar retenção e base legal de eventos de supressão, validar cobertura integral do Supabase e exercício humano com evidências privadas. MFA, canal de atendimento, fornecedores e revisão jurídica continuam pendentes. Nenhum merge, alteração remota, contratação ou abertura pública autorizado; preservar PRs #10 e #13.
