# Dicionário de dados
Schema bidu_mvp; NN = NOT NULL; N = nullable. UUID gerado pelo banco para ids próprios; timestamps created_at NN default now(), updated_at NN atualizado pelo servidor onde existente. Texto trim e limites validados no banco; sem campos livres extensos ou dados reais.
## Enums
profile_status: active, suspended, closed; role: tutor, caregiver, admin; species: dog, cat, other (passeio MVP restrito a dog até validação operacional); size: small, medium, large; review_status: pending, approved, rejected, suspended; walk_status: requested, accepted, rejected, expired, cancelled, in_progress, completed; privacy_event_type: notice_acknowledged, consent_granted, consent_revoked, rights_requested, rights_resolved (não presumir consentimento como base de todo tratamento).
| Tabela | Colunas e restrições |
|---|---|
| profiles | user_id uuid PK/FK auth.users NN; display_name varchar(120) NN 2..120; status profile_status NN default active; created_at, updated_at. |
| user_roles | user_id uuid FK profiles NN; role role NN; PK(user_id,role); granted_at timestamptz NN; granted_by uuid FK profiles N (bootstrap local explícito apenas); sem alteração pelo cliente. |
| pets | id uuid PK; tutor_id uuid FK profiles NN; name varchar(80) NN 1..80; species species NN; size size NN; notes varchar(500) N (instruções mínimas sem endereço/documentos); created_at; UNIQUE(id,tutor_id). |
| caregiver_profiles | user_id uuid PK/FK profiles NN; bio varchar(500) N; review_status review_status NN default pending; created_at,updated_at. |
| availability_slots | id uuid PK; caregiver_id uuid FK caregiver_profiles NN; start_at,end_at timestamptz NN CHECK end_at>start_at; exclusão de sobreposição. |
| walks | id uuid PK; tutor_id uuid FK profiles NN; caregiver_id uuid FK caregiver_profiles N, exigido pelas operações MVP; start_at,end_at timestamptz NN CHECK end_at>start_at; status walk_status NN default requested; created_at,updated_at; UNIQUE(id,tutor_id); request_key uuid NN UNIQUE(tutor_id,request_key); CHECK tutor_id<>caregiver_id quando designado. |
| walk_pets | walk_id,pet_id,tutor_id uuid NN; PK(walk_id,pet_id); FKs compostas conforme ERD; nenhuma alteração após criação. |
| walk_events | id uuid PK; walk_id uuid FK walks NN; actor_id uuid FK profiles N (sistema apenas); from_status walk_status N (criação), to_status walk_status NN; operation_key uuid NN UNIQUE(walk_id,operation_key); created_at; append-only para clientes. |
| privacy_events | id uuid PK; user_id uuid FK profiles NN; event_type privacy_event_type NN; policy_version varchar(50) N (obrigatória para ciência/consentimento); created_at; append-only; sem detalhes de pedido ou PII adicional. |
## Exclusão e retenção
FK RESTRICT por padrão. Desativação lógica de perfil, revogação de papel e atendimento de exclusão controlado; não prometer anonimização mantendo UUID vinculável. Pets sem referência podem ser excluídos pelo tutor; com referência, fluxo administrativo após avaliação. Eventos imutáveis para cliente, mas sujeitos a retenção e exclusão legal autorizada. Antes de produção definir prazos por finalidade, base legal, exceções, anonimização/exclusão, backups/logs; 180 dias da waitlist não se aplica automaticamente. Nenhum endereço exato, GPS, documentos, pagamentos ou dados de menores nesta versão.
