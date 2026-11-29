# ContaOS — Regras obrigatórias para qualquer agente de IA

## Desenvolvimento e continuidade

A [`GOVERNANCA_DESENVOLVIMENTO_4_1.md`](docs/prompts/GOVERNANCA_DESENVOLVIMENTO_4_1.md) rege escopo, risco, execução e homologação. Consulte o checkpoint oficial e os requisitos aplicáveis, a partir de `00_AI_LEIA_ANTES_DE_ALTERAR.md`. A sequência cumulativa e o catálogo de 100 regulares e 97 atômicos continuam no `docs/prompts/P0_PRIORIDADE_ZERO_ORDEM_POR_VERSAO_4_1.md`. Em caso de dúvida sobre um controle material, confira a fonte original antes de alterar o comportamento.

## Fonte de verdade

1. decisão funcional mais recente expressamente aprovada;
2. PRD Mestre 4.1;
3. Premissas Funcionais e Técnicas 4.1;
4. Arquitetura Oficial Lovable + Supabase;
5. Zero-Drift e matriz 96/96;
6. migrations/RLS/RPC/Edge/tests já certificados no HML;
7. documentação auxiliar/prompts.

Nenhuma IA pode alterar premissa funcional para facilitar implementação.

## Regras absolutas

- Backend oficial: Supabase próprio. Não criar backend paralelo.
- `contaos9999/develop` é HML. `contaos9999/prod` não deve receber mudanças durante desenvolvimento/homologação.
- O backend HML 4.1 já está certificado. Frontend deve reutilizá-lo; mudança de backend exige tarefa própria e novos gates.
- Nenhum secret, `service_role`, senha, chave de IA ou token privado em frontend/Git/log de usuário.
- Toda tabela de negócio exposta usa RLS; autorização material é backend-side.
- Frontend nunca calcula nem atualiza diretamente status críticos.
- `PODE APRESENTAR AO CONTRATANTE` exige 100% dos requisitos obrigatórios/aplicáveis conformes + parecer interno + contexto atual.
- `PODE REAPRESENTAR AO CONTRATANTE` exige 100% dos apontamentos da rodada tratados + reanálise/contexto atual.
- `VALIDADA` somente após parecer final favorável do contratante.
- Documento não é sobrescrito; correção gera nova versão.
- Alteração material após liberação invalida portão e exige nova análise.
- Alerta histórico transversal de outro contrato é informativo e não integra o portão de 100% por si só.
- Regra preventiva material exige fonte/governança e aprovação humana.
- IA sugere/fundamenta; decisão material permanece humana.
- Mensagens de usuário em PT-BR amigável.
- Migration aplicada nunca é reescrita.

## Zero-Drift

Antes de editar, confirme escopo no `docs/tasks/active-task.json`. Não altere caminho proibido nem expanda escopo por conveniência. Database/RLS/Edge/Auth só podem mudar quando explicitamente autorizados. Rode testes, audit diff, Architecture Guard, Context Gate, scan de secrets e CI.
