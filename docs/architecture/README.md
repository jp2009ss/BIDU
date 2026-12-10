# BIDU — M2.1
Especificação de referência para a Issue #3. Estado: proposta revisada tecnicamente, aguardando aprovação; nenhuma migration aplicada. Base: main 9528840, PR #2 já integrada. A Issue #3 descreve o estado anterior ao merge; o piloto continua fechado.
- [ADR-001](ADR-001.md): stack e limites.
- [Arquitetura](COMPONENTS.md): módulos, ambientes e fluxos.
- [ERD](ERD.md): entidades e integridade.
- [Dicionário](DATA-DICTIONARY.md): colunas, tipos, nulabilidade.
- [RLS](RLS-MATRIX.md): grants, políticas, RPC.
- [Regras](BUSINESS-RULES.md): estados, atores e concorrência.
- [Plano de homologação](VALIDATION.md): M2.2/M2.3.
Somente ambiente local e dados sintéticos. Não abrir cadastro, conectar Auth remoto, aplicar SQL remoto ou alterar a waitlist. Consultar [travas de lançamento](../CHECKLIST-LANCAMENTO.md). A revisão técnica não substitui aprovação do controlador nem revisão jurídica.

Revisão: cuidador obrigatório, admin exclusivo, auditoria privada, encerramentos excepcionais, contrato de idempotência e conflitos cruzados de papéis especificados. São decisões de arquitetura propostas para homologação, não evidência de segurança executada. Nove tabelas operacionais e uma de auditoria privada; allowlist de pré-seleção local será definida antes de expor consultas.
