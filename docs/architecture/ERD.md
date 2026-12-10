# ERD — modelo lógico M2.1
```mermaid
erDiagram
    AUTH_USERS ||--o| PROFILES : possui
    PROFILES ||--o{ USER_ROLES : recebe
    PROFILES ||--o{ PETS : cadastra
    PROFILES ||--o| CAREGIVER_PROFILES : possui
    CAREGIVER_PROFILES ||--o{ AVAILABILITY_SLOTS : disponibiliza
    PROFILES ||--o{ WALKS : solicita
    CAREGIVER_PROFILES o|--o{ WALKS : designado
    WALKS ||--|{ WALK_PETS : inclui
    PETS ||--o{ WALK_PETS : participa
    WALKS ||--o{ WALK_EVENTS : registra
    PROFILES ||--o{ PRIVACY_EVENTS : possui
```
Nove tabelas próprias, auth.users gerenciada pelo Supabase. Perfil 0..1 durante provisionamento; somente perfil ativo pode operar. Walk solicita cuidador específico no MVP local, desde requested (sem marketplace aberto); caregiver_id anulável apenas para compatibilidade de modelagem, não admitido pela RPC de criação ou aceite. Rejeição permitida ao cuidador designado. Cada passeio possui ao menos um pet pertencente ao tutor: FKs compostas (walk_id,tutor_id) e (pet_id,tutor_id), mais RPC atômica e teste de integridade diferida; tutor_id redundante em walk_pets para integridade. Identidade do tutor e vínculos imutáveis após criação.
## Integridade temporal
Intervalos [start_at,end_at) em UTC timestamptz; excluir sobreposição em disponibilidade por cuidador e em passeios accepted/in_progress por cuidador e tutor (GiST/exclusion com btree_gist, confirmar local). Aceite exige slot que cubra o intervalo; bloqueio transacional do cuidador/slot para evitar alteração simultânea. Slots com passeios ativos não podem ser removidos ou reduzidos. Status final não reserva agenda. FKs RESTRICT por padrão; remoção por fluxo explícito após avaliação de conservação. Índices de FK e filtros por dono/status/datas; evitar índices duplicados.
