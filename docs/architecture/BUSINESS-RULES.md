# Regras de negócio — M2.1 revisado
```mermaid
stateDiagram-v2
    [*] --> requested
    requested --> accepted
    requested --> rejected
    requested --> cancelled
    requested --> expired
    accepted --> in_progress
    accepted --> cancelled
    accepted --> no_show
    in_progress --> completed
    in_progress --> interrupted
    completed --> [*]
    rejected --> [*]
    cancelled --> [*]
    expired --> [*]
    no_show --> [*]
    interrupted --> [*]
```
| ID | Regra |
|---|---|
| RN-001 | Tutor e cuidador acumuláveis; admin exclusivo; perfil ativo e papel vigente exigidos. |
| RN-002 | Admin bootstrap local; sem autoatribuição ou promoção a admin pela API; review_status somente operação administrativa auditada. |
| RN-003 | Pet pertence a tutor imutável; dono gerencia. |
| RN-004 | Cuidador aprovado, ativo e designado desde requested; identidade distinta do tutor e imutável. |
| RN-005 | Ao menos um cão pertencente ao tutor, sem duplicatas; espécie imutável se referenciada. |
| RN-006 | Criação exige intervalo futuro, start<end; comparar instantes, exibir fuso local. |
| RN-007 | Aceite exige slot integral e nenhum conflito de agenda da mesma pessoa em qualquer papel. |
| RN-008 | Locks de perfil em ordem UUID, revalidar estado/roles/slots após locks, constraint de exclusão e versionamento; todos escritores obedecem ao protocolo. |
| RN-009 | Apenas transições abaixo, sem UPDATE arbitrário. |
| RN-010 | Toda transição registra evento na mesma transação, ator derivado de auth.uid() ou sistema autorizado; versão incrementada. |
| RN-011 | Estados finais imutáveis; nenhuma reabertura. |
| RN-012 | Somente dados sintéticos, local, sem publicação. |
| RN-013 | Suspensão/revogação impede novas operações normais imediatamente; passeios ativos exigem resolução auditada, não liberam agenda silenciosamente. |
| RN-014 | Uma pessoa não pode iniciar passeio se tiver outro in_progress em qualquer papel, mesmo após end_at planejado. |
## Transições
| Origem | Destino | Ator e condição |
|---|---|---|
| inexistente | requested | tutor ativo com papel; cuidador aprovado designado; pets próprios; início futuro |
| requested | accepted | cuidador designado ativo/aprovado com papel, tutor ativo, antes de start_at, slot integral e sem conflitos |
| requested | rejected | cuidador designado ativo com papel, antes de start_at |
| requested | cancelled | tutor ativo com papel, antes de start_at; ou admin ativo auditado antes de start_at |
| requested | expired | sistema local autorizado, now>=start_at |
| accepted | cancelled | tutor ou cuidador designado ativo com papel, ou admin auditado, antes de start_at |
| accepted | in_progress | cuidador designado ativo/aprovado com papel, tutor ativo; start_at<=now<end_at, sem outro in_progress para qualquer participante |
| accepted | no_show | sistema local autorizado ou admin auditado, now>=end_at |
| in_progress | completed | cuidador designado ativo/aprovado com papel; now>=início efetivo |
| in_progress | interrupted | admin ativo auditado com motivo operacional allowlist; sem reabrir nem apagar eventos |
Admin resolve exceções apenas pelos caminhos da tabela; não altera participante/horário nem fabrica conclusão. Nenhum job remoto. Ações administrativas só após trilha privada implementada. Durante suspensão, admin pode cancelar antes do início, encerrar como no_show após o intervalo ou interromper in_progress; intervalo intermediário mantém reserva. Segurança operacional real e política de incidentes ainda precisam de aprovação antes de produção.
## Idempotência
Criação: chave UUID por tutor; transição: UUID por passeio (inclui evento inicial, com chave distinta ou contrato explícito de namespace); admin: UUID global. Cliente gera e reutiliza a mesma chave em retry. Fingerprint SHA-256 de JSON canônico com versão do contrato, tipo de operação, ator, alvo, versão esperada e parâmetros relevantes normalizados (IDs ordenados sem duplicata, horários UTC). Nunca incluir segredo/PII desnecessária. Chave existente + mesmo fingerprint: retornar identificador, estado e versão registrados na operação original, não estado atual; chave divergente: conflito, sem mutação. Checar identidade, papel e escopo atuais antes de retornar resultado de retry; ator suspenso/revogado recebe negação. Checar idempotência antes de rejeitar versão/estado esperado desatualizado; primeira execução exige expected_version para transição. Criação retorna requested/version 1 mesmo se passeio avançou. Em concorrência, serializar sob locks e constraints UNIQUE; se conflito de inserção, ler registro vencedor e comparar após revalidação. Eventos e mutation atômicos, rollback integral. Para admin, resultado mínimo via result_code; leituras de suporte sempre nova operação auditada e dados reautorizados, sem cache de conteúdo privado. Sem pagamentos ou penalidades.
