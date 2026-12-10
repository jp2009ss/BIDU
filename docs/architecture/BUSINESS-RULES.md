# Regras de negócio — M2.1
```mermaid
stateDiagram-v2
    [*] --> requested
    requested --> accepted
    requested --> rejected
    requested --> cancelled
    requested --> expired
    accepted --> in_progress
    accepted --> cancelled
    in_progress --> completed
    completed --> [*]
    rejected --> [*]
    cancelled --> [*]
    expired --> [*]
```
| ID | Regra |
|---|---|
| RN-001 | Tutor e cuidador acumuláveis; perfil ativo e papel exigidos. |
| RN-002 | Admin não autoatribuído; cuidador não altera review_status. |
| RN-003 | Pet pertence a um tutor imutável; somente dono gerencia. |
| RN-004 | Cuidador aprovado e ativo, diferente do tutor, designado na solicitação. |
| RN-005 | Pelo menos um pet do tutor, sem duplicatas; cães no incremento inicial. |
| RN-006 | Intervalo futuro, start<end, UTC; exibir no fuso local. |
| RN-007 | Aceite requer disponibilidade integral e ausência de sobreposição do cuidador e tutor. |
| RN-008 | RPC atômica bloqueia linha/agenda, verifica estado esperado e constraints; aceitar simultaneamente apenas uma vez. |
| RN-009 | Transições exclusivas da tabela abaixo; sem UPDATE arbitrário. |
| RN-010 | Cada transição, inclusive criação, insere evento na mesma transação; ator derivado de auth.uid(), sistema apenas fluxo privilegiado. |
| RN-011 | Estados finais imutáveis; correção por procedimento auditado futuro. |
| RN-012 | Dados exclusivamente sintéticos e execução local até autorização. |
## Transições
| Origem | Destino | Ator e condição |
|---|---|---|
| inexistente | requested | tutor ativo; cuidador aprovado designado, pets próprios, início futuro |
| requested | accepted | cuidador designado aprovado, antes do início, slot integral e sem conflito |
| requested | rejected | cuidador designado, antes do início |
| requested | cancelled | tutor, antes do início |
| requested | expired | sistema autorizado, início atingido; sem agendar job remoto |
| accepted | cancelled | tutor ou cuidador designado, antes do início efetivo do passeio; MVP permite cancelamento antes de start_at; exceções operacionais fora do escopo |
| accepted | in_progress | cuidador designado aprovado, start_at <= now < end_at |
| in_progress | completed | cuidador designado; encerramento não anterior ao início efetivo (evento in_progress) |
Sem cancelamento arbitrário in_progress; incidentes/encerramento excepcional precisam de fluxo próprio antes da operação real. Passeios accepted não iniciados até end_at exigem resolução administrativa futura; no MVP local sinalizar pendência, não transicionar silenciosamente.
## Idempotência e concorrência
request_key por tutor, operation_key por passeio; repetir mesma operação com mesmos parâmetros retorna resultado anterior, payload/ator divergentes rejeitados (persistir dados mínimos da operação ou verificar estado/evento; definir contrato na M2.2). Trava de linha e exclusão GiST são complementares; serializar alterações de slot/aceite com ordem de locks estável. Rollback integral se qualquer evento/constraint falhar. Não introduzir pagamentos, reembolsos ou penalidades.
