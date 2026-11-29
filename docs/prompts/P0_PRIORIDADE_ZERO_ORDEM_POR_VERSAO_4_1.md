# REGRA CANÔNICA P0 — execução por versão, certificação por versão e GO/NO-GO global

**DECISÃO EXPRESSA DO RESPONSÁVEL PELO CONTAOS 4.1: 04/11/2026, Brasília.** Regra constitucional de **PRIORIDADE ZERO, ADITIVA** a PRD/Premissas/Arquitetura, 96 requisitos, Brand-01, Zero-Drift, RLS, LGPD, tipo imutável, TDD/CI/Teste C e aprovações humanas já existentes. **É obrigatória a leitura antes de PLAN, BUILD, teste, auditoria ou documentação** por qualquer desenvolvedor, pessoa, agente ou automação, seja frontend GitHub, Lovable, backend Supabase ou IDE. Nenhum agente pode usar a antiga ordem meramente numérica dos prompts para avançar de versão.

> **Emenda P0-CERT-LIVE-001 (22/11/2026; vigência após merge protegido):** V1–V5 são certificadas por provas automatizadas de código, integração, segurança, regressões, CI e revisão independente. Contraprovas LIVE autenticadas não bloqueiam individualmente V1–V5; ficam obrigatórias no GATE PROD após todas as cinco versões, sem PASS presumido ou autorização automática de PROD. Ver `P0_CERT_LIVE_001_2026-11-22.md`.

## Sequência do planejamento

Use a [governança vigente](GOVERNANCA_DESENVOLVIMENTO_4_1.md). O catálogo preserva **100 prompts regulares** e **97 prompts atômicos**. Os blocos identificam o escopo cumulativo a comprovar em cada versão. Entregas com dependências materiais satisfeitas podem avançar em paralelo. PRIORIDADE ZERO se aplica aos riscos materiais definidos na governança.

### Sequência obrigatória dos 57 regulares ainda restantes

1. **ContaOS V1:** 43 (V1-22 Ingestão de histórico), **75 (V1-23 Trilha de auditoria)**, auditoria retroativa individual do histórico 00–42 e certificado integrado V1. **V1 AINDA NÃO CERTIFICADA.**
2. **ContaOS V2:** 44,45,46,47,48,49,76,77; certificado integrado V2. **Não iniciar antes da V1 certificada.**
3. **ContaOS V3:** 50,51,52,53,54,55,78,79; certificado integrado V3. **Não iniciar antes da V2 certificada.**
4. **ContaOS V4:** 56,57,58,59,80,81,82,83; certificado integrado V4. **Não iniciar antes da V3 certificada.**
5. **ContaOS V5:** 60,61,62,63,64,65,66,84,85,86,87,88,89; certificado integrado V5. **Não iniciar antes da V4 certificada.**
6. **Certificação global V1–V5:** 67,68,69,70,71,72,73,74,90,91,92,93,94,95,96,97,98,99, cada qual com prova própria. O PROMPT 74 não substitui o GO/NO-GO final do 99. **PROD só após homologação integral e autorização expressa; nunca promover automaticamente.**

**Contagem:** 43 regulares 00–42 no histórico (sem presumir certificação retrospectiva) + **57 a executar** = **100 únicos**. A sequência funcional por versão não altera o texto, ID, intenção ou aceite de nenhum prompt original.

### Atômicos obrigatórios

- `000`: BRAND-01 transversal;
- `001–024`: 24 requisitos V1;
- `025–043`: 19 requisitos V2;
- `044–054`: 11 requisitos V3;
- `055–074`: 20 requisitos V4;
- `075–084`: 10 requisitos V5;
- `085–096`: 12 RNF, NFR-001 a NFR-012, aplicáveis transversalmente a cada versão quando pertinentes e novamente à homologação global.

**97 no total = 1 identidade visual + 84 RF + 12 NFR.** Atômicos são requisitos transversais/funcionais, **não** 97 novas telas ou 97 BUILDs artificiais. Cada prompt regular deve localizar e confrontar seus requisitos com a fonte original, registrar PLAN/GATE, implementações e provas, sem confundir inventário com certificação.

### Validação e registro

Cada versão tem uma homologação consolidada com cobertura funcional, interna e cumulativa, evidência nativa dos testes, revisão assistida autêntica e readback da integração. A promoção a PROD requer autorização e validação humana próprias.

### Proveniência

Fonte regular: `Manual_Mestre_Prompts_4_1_100_PRD.docx`, SHA-256 `8a15d96568d021ac86fdd45e79038e2cb969d69c12b2edb84f012a6129b8940e`. Caderno atômico 000–096 SHA-256 `d9faaae47de4b697b18ad7fb71e4738384514936813cd5b18779f4cb8aed83b8`. Catálogo original consolidado `docs/prompts/PROMPT_TRACKS_4_1.json` permanece **intocado**; fonte normativa/PRD e hashes não são reescritos por esta instrução.
