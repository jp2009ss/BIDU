# ERD — modelo lógico M2.1 revisado
```mermaid
erDiagram
    AUTH_USERS ||--o| PROFILES : possui
    PROFILES ||--o{ USER_ROLES : recebe
    PROFILES o|--o{ USER_ROLES : concede
    PROFILES ||--o{ PETS : cadastra
    PROFILES ||--o| CAREGIVER_PROFILES : possui
    CAREGIVER_PROFILES ||--o{ AVAILABILITY_SLOTS : disponibiliza
    PROFILES ||--o{ WALKS : solicita
    CAREGIVER_PROFILES ||--o{ WALKS : designado
    WALKS ||--|{ WALK_PETS : inclui
    PETS ||--o{ WALK_PETS : participa
    PROFILES ||--o{ WALK_PETS : proprietario
    WALKS ||--|{ WALK_EVENTS : registra
    PROFILES o|--o{ WALK_EVENTS : atua
    PROFILES ||--o{ PRIVACY_EVENTS : possui
    PROFILES o|--o{ PRIVACY_EVENTS : atua
    WALKS o|--o{ ADMIN_EVENTS : referencia
    PROFILES o|--o{ ADMIN_EVENTS : atua
    PROFILES ||--o{ ADMIN_EVENTS : alvo
```
Nove tabelas operacionais em bidu_mvp, mais admin_events em bidu_mvp_private. auth.users é gerenciada pelo Supabase. Perfil 0..1 durante provisionamento; usuário precisa de perfil ativo e papel vigente. Cuidador obrigatório desde requested (NOT NULL); tutor e cuidador distintos e imutáveis. Não permitir transferência de propriedade de pet. walk_pets contém tutor_id redundante para FKs compostas (walk_id,tutor_id) e (pet_id,tutor_id). Criação e evento inicial na mesma transação; constraint trigger diferido verifica ao menos um pet e evento inicial em cada passeio existente ao commit, inclusive remoção de vínculo/evento por operação privilegiada. Testar INSERT/DELETE/UPDATE relevantes e exclusão legítima controlada. Eventos de caminhada encadeados por versão monotônica; versão do passeio corresponde ao último evento. FKs RESTRICT por padrão. 
## Integridade temporal e concorrência
Intervalos [start_at,end_at) em timestamptz, comparados como instantes; EXCLUDE GiST em slots por cuidador e em walks por tutor e cuidador para accepted/in_progress (btree_gist local). Locks transacionais de perfis envolvidos em ordem UUID crescente, antes de locks de passeio/slot, para serializar aceite, cancelamento, alteração de disponibilidade, aprovação/suspensão e revogação de papéis. Todos escritores seguem o protocolo, inclusive admin; revalidar estado após lock. Verificar conflito da mesma pessoa em ambos os papéis sob lock (constraints separadas não cobrem cruzamento). Aceite exige um slot único que cubra intervalo. Slot não pode ser removido/reduzido se deixar passeio accepted/in_progress descoberto. Passeio in_progress que ultrapassa end_at impede novo início para qualquer participante até conclusão/encerramento; aceite futuro pode existir, mas início revalida atividade aberta. Índice parcial UNIQUE por cuidador e por tutor em in_progress e validação cruzada sob lock. Estados terminais liberam reserva. Índices de FK e filtros por dono/status/data; não duplicar índices de PK/UNIQUE. 
