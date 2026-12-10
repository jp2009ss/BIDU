# Matriz RLS / CRUD
Deny by default: anon sem grants em todas as tabelas e RPCs MVP; PUBLIC sem EXECUTE; authenticated somente grants estritamente necessários e RLS. SELECT por linha não limita coluna: projeções/RPC com retorno explícito para dados mínimos de outros participantes. Admin não implica acesso irrestrito. Todas operações exigem perfil ativo, papel vigente consultado no banco. Papéis cumulativos não removem condições de propriedade.
Legenda: R leitura; C criação; U alteração; D exclusão; P RPC controlada; — negado.
| Entidade | Tutor | Cuidador | Admin |
|---|---|---|---|
| profiles | R próprio, U display_name próprio | idem | P suporte justificado |
| user_roles | R próprios | R próprios | P atribuir/revogar auditado |
| pets | C/R/U/D próprios (D sem referência; U não muda tutor) | P projeção mínima para passeio atribuído ativo | P suporte |
| caregiver_profiles | P projeção mínima de aprovado designado | R próprio, P criar/editar bio | P revisar |
| availability_slots | P horários mínimos do cuidador aprovado | R próprios, P C/U/D | P suporte |
| walks | R próprios, P solicitar/cancelar | R designados, P aceitar/rejeitar/iniciar/concluir/cancelar | P intervenção limitada |
| walk_pets | R dos próprios passeios | P projeção mínima dos atribuídos | P suporte |
| walk_events | R dos próprios passeios | R dos atribuídos (projetar se necessário) | P auditoria |
| privacy_events | R próprios | R próprios | P atendimento autorizado |
## Implementação M2.2
RLS habilitada em todas as nove tabelas; USING e WITH CHECK em UPDATE; SELECT policy para UPDATE; column grants somente display_name/atributos mutáveis de pets; sem alteração direta de status, papéis, identidade, eventos, agenda e vínculos. Nenhum INSERT/UPDATE/DELETE direto em walks/walk_pets/walk_events/privacy_events/user_roles. Auxiliares de autorização em schema privado, evitar recursão de policies. RPC SECURITY INVOKER quando viável; se SECURITY DEFINER necessário, proprietário dedicado com menor privilégio, search_path vazio, nomes qualificados, auth.uid() obrigatório e checks de papel, propriedade e transição explícitos; REVOKE EXECUTE FROM PUBLIC e grant específico. Não expor helpers; avaliar funções com acesso privilegiado no teste. Acesso à role service_role somente servidor; não utilizá-la para CRUD normal de usuário.
Admin inicial criado por seed local controlado; promoção/revogação futura exige fluxo administrativo autorizado e auditado, sem autoelevação. Auditoria de gestão de papéis e acesso administrativo exigirá desenho de trilha separada privada antes de habilitar essas operações (M2.2); enquanto ausente, RPC administrativa negada. Nenhum acesso de admin de aplicação a auth.users. Testar usuários com papéis múltiplos e suspensão/revogação sem depender de refresh do JWT. Projeção de cuidador não deve expor notas de pets fora de accepted/in_progress nem identidade de terceiros além do necessário.
