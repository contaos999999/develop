# Governança de desenvolvimento do ContaOS 4.1

Vigência a partir da integração protegida desta alteração. Esta norma substitui os procedimentos incompatíveis nos planos, ADRs, prompts e normas anteriores, inclusive a emenda da PR frontend #873 quanto à suspensão e à futura certificação combinatória do Fiscal Universal. Os requisitos e as evidências históricos continuam identificados por suas fontes e commits originais.

## Entrega funcional

A unidade de trabalho é uma entrega coerente, com objetivo, requisitos, impacto, dependências, arquivos de escopo e testes pertinentes. Use a mesma PR para planejamento, implementação e correção. Organize entregas independentes em paralelo quando os contratos e as pré-condições materiais permitirem. Mantenha os 100 regulares, 97 atômicos e a sequência cumulativa V1 a V5. Cada versão reúne as evidências funcionais, de integração interna e cumulativa em uma homologação única. A preparação e a implementação da próxima entrega podem começar assim que suas dependências técnicas estiverem disponíveis.

O fluxo é planejamento da entrega, implementação, testes e correções, regressões pertinentes, revisão assistida com `edivan5002`, merge protegido, validação funcional e atualização do checkpoint. Uma falha material, recorrente, crítica ou de causa desconhecida tem causa, impacto e regressão documentados na própria PR ou nos testes. RED/GREEN pode ser reproduzido no mesmo PR. A evidência nativa do GitHub substitui documentos, commits, aprovações e recibos separados dedicados exclusivamente a formalizar essas etapas.

## Risco e controles materiais

Classifique como P0 o risco material para segurança, privacidade, autorização, isolamento entre organizações, dados, integridade financeira ou contábil, compatibilidade, conformidade legal ou função essencial. Trate o defeito antes de integrar a entrega afetada. Registre os demais achados no backlog e no checkpoint quando afetarem a continuidade. Preserve as proteções da branch, o review elegível no HEAD, a autorização material de alterações sensíveis, RLS e grants mínimos, Supabase como autoridade, tipos certificados, regras de negócio, histórico de dados e migrações aplicadas.

O CI executa a compilação, verificações estáticas, testes de contrato e de negócio, regressões e verificações de segurança pertinentes. Mudanças de banco preservam migrations imutáveis, compatibilidade com dados existentes e testes positivos e negativos de autorização. Mudanças visuais preservam a identidade, a acessibilidade e as verificações de navegador aplicáveis. Ausência ou falha de teste material implica pendência da entrega. Agrupe verificações que usam o mesmo ambiente, mantenha regressões integrais nos marcos relevantes e use dados controlados no CI e HML.

## Fiscal Universal

A fiscalização passa a integrar o CI por unidade, integração, navegação, segurança, regressão e casos adversariais definidos por risco. Cubra cada requisito efetivo e as interações com impacto real, incluindo combinações críticas e comportamento de negação de acesso. Identifique a fonte, o teste e o run correspondente no GitHub. A prova deve ser inspecionável e rastreável ao SHA e ao ambiente em que rodou.

A contagem combinatória integral, as testemunhas individuais em duplicidade, N16/N17 como recibos administrativos e os gates semânticos que exigiam o mesmo resultado em ciclos deixam de ser condições gerais de entrega. As exigências materiais antes verificadas por esses mecanismos continuam aplicáveis e devem aparecer nas suítes e na matriz de cobertura. O produtor e os registros legados, inclusive o lote de 217 pares e 434 vínculos, ficam preservados como histórico, sem mudança de resultados. A PR frontend #690 conserva seu histórico e seu estado real. Qualquer reaproveitamento do seu código é avaliado pelas entregas que precisam dele e passa por CI e merge protegido. Nenhuma certificação fiscal, ativação de App, fila ou promoção a produção decorre da substituição metodológica.

## Homologação, revisão e continuidade

Registre por versão o escopo obrigatório, os dois HEADs, os runs e seus resultados, a revisão assistida, os cenários comprovados, as pendências, as limitações e a integração. Registre PASS somente após a comprovação dos itens obrigatórios e leia o resultado no GitHub. Preserve os certificados anteriores no escopo e modalidade originais.

A análise técnica pode ser automatizada. A revisão formal assistida deve ser autêntica, elegível pelas proteções e vinculada ao HEAD, na conta `edivan5002`. Mudança de código invalida a revisão do SHA anterior. A validação humana para PROD continua em decisão própria. Esta governança é aplicável a desenvolvimento e HML.

O checkpoint oficial fica no [frontend](https://github.com/contaos999999/contaos-hml-control/blob/main/docs/frontend/ESTADO_E_RETOMADA_CONTAOS_4_1.md). Registre nele a última etapa comprovada, pendências materiais e próxima atividade na própria entrega quando mudarem. Os resumos de execução do GitHub Actions registram o SHA e os resultados nativos. Confira a integração e os runs reais antes de declarar uma etapa finalizada. Após a implantação desta governança, a próxima atividade funcional é a homologação pendente de 77A, seguida de 77B e da homologação consolidada da V2.
