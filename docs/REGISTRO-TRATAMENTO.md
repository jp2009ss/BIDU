# Inventário de operações de tratamento

Revisão: 09/12/2026. **Minuta operacional para piloto com dados fictícios; aprovação do controlador pendente.** Não inserir dados pessoais, segredos, contratos privados ou evidências de incidentes neste repositório público.

| Operação | Dados e finalidade | Base legal proposta / situação | Destino e retenção |
|---|---|---|---|
| Lista de espera | Nome, e-mail, WhatsApp, perfil; inscrição e avisos | Consentimento art. 7 I; v3 registrado, aprovação pendente | Supabase US West; 180 dias piloto |
| Evidência de consentimento | Versão, data, criação | Demonstrar consentimento art. 8; avaliar conservação legal | Mesma linha, 180 dias piloto |
| Aquisição | source/campaign associados à inscrição | Base e necessidade pendentes; remover ou validar antes de coleta real | Supabase; 180 dias piloto |
| Segurança | Token Turnstile transitório, sinais técnicos, IP por provedores | Avaliar necessidade, base e papéis; não presumir legítimo interesse sem avaliação | Cloudflare/Render/Supabase; prazos pendentes |
| Contador | Total agregado; sem dados individuais na resposta | Informação agregada; cache local 15 segundos | Edge Function |
| Atendimento | Contato, pedido, evidência mínima | Direitos e obrigações legais quando aplicáveis | Canal privado; prazo pendente |

Fluxo: navegador → Render (site) → Supabase Edge → Cloudflare Siteverify (token) → PostgreSQL; contador retorna total. Não há armazenamento de formulário no navegador nem Pixel ativo. O site não opera passeios, pagamentos ou rastreamento real. Validar inventário e bases por finalidade antes do lançamento; registrar responsável, aprovação, destinatários e revisão. Base legal do tratamento e mecanismo de transferência são avaliações distintas.

Referência: [LGPD, arts. 6, 7, 9, 33 e 37](https://planalto.gov.br/ccivil_03/_ato2015-2018/2018/lei/l13709compilado.htm).

## Revisão proposta v4
WhatsApp opcional; e-mail, nome e perfil obrigatórios. Não coletar parâmetros UTM no frontend nem persistir atribuição individual no backend; campos legados source/campaign vazios para v4. Consentimento explícito, versão v4 exigida e persistida pelo servidor, data gerada no banco; registros v2/v3 não alterados. Retenção de 180 dias aprovada, exceções legais e fornecedores ainda pendentes.
