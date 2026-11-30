alter table public.competencias add column competencia_referencia date;
alter table public.apontamentos_contratante
  add column descricao text,add column status text,add column criado_em timestamptz,
  add column id_parecer_origem uuid,add column id_arquivo_origem uuid,add column sha256_arquivo_origem text;
alter table public.tarefas_diligencia add column id_apontamento uuid,add column validacao_solucao text;
alter table public.arquivos add column sha256 text;
alter table public.apresentacoes_contratante add column apresentado_em timestamptz;
alter table public.eventos_auditoria add column id_usuario uuid,add column antes jsonb,
  add column criado_em timestamptz default clock_timestamp();
create table public.pareceres_contratante (
  id uuid primary key,id_organizacao uuid,id_contrato uuid,id_competencia uuid,id_ciclo uuid,id_arquivo uuid
);
create table public.requisitos_competencia (
  id uuid primary key,id_organizacao uuid,id_contrato uuid,id_competencia uuid,origem_tipo text,
  origem_id uuid,origem_versao text,hash_snapshot text
);
create table public.desfechos_apontamentos (
  id uuid primary key,id_organizacao uuid,id_contrato uuid,id_competencia uuid,id_apontamento uuid,
  id_contestacao uuid,tipo_desfecho text,criado_em timestamptz
);
create table public.regras_candidatas (
  id uuid primary key default gen_random_uuid(),id_organizacao uuid,id_contrato uuid,origem_tipo text,
  origem_id uuid,descricao text,fonte jsonb,efeito_proposto text,status text,criado_por uuid,
  criado_em timestamptz default clock_timestamp()
);
create function privado.v247_pode_revisar(uuid) returns boolean language sql stable as $$
  select coalesce(current_setting('fixture.review_denied',true),'')<>'true'
$$;
create function privado.exigir_permissao_rbac(uuid,text,text,uuid) returns void language plpgsql as $$
begin
  if $2<>'competencias' or $3<>'consultar' or not privado.usuario_tem_acesso_contrato($4) then
    raise exception using errcode='42501',message='Escopo negado';
  end if;
end;
$$;
create or replace function privado.registrar_evento_auditoria(uuid,text,text,uuid,jsonb,jsonb)
returns uuid language sql as $$
  insert into public.eventos_auditoria(id_organizacao,id_usuario,evento,entidade,id_entidade,antes,depois)
  values($1,auth.uid(),$2,$3,$4,$5,$6) returning id
$$;

select set_config('fixture.actor',fixture_id(5)::text,false);
update public.competencias set competencia_referencia=case when id=fixture_id(120) then date '2026-01-01' else date '2026-02-01' end;
update public.arquivos set sha256=repeat('4',64) where id=fixture_id(40);
insert into public.pareceres_contratante values
  (fixture_id(60),fixture_id(1),fixture_id(2),fixture_id(120),fixture_id(20),fixture_id(40)),
  (fixture_id(61),fixture_id(1),fixture_id(2),fixture_id(121),fixture_id(21),fixture_id(40));
insert into public.requisitos_competencia values
  (fixture_id(62),fixture_id(1),fixture_id(2),fixture_id(120),'regra_conformidade',fixture_id(91),'1',repeat('1',64)),
  (fixture_id(63),fixture_id(1),fixture_id(2),fixture_id(121),'regra_conformidade',fixture_id(91),'1',repeat('2',64)),
  (fixture_id(64),fixture_id(1),fixture_id(3),fixture_id(122),'regra_conformidade',fixture_id(91),'1',repeat('3',64));
insert into public.apontamentos_contratante values
  (fixture_id(65),fixture_id(1),fixture_id(2),fixture_id(120),fixture_id(20),'Documento ausente','resolvido',
    '2026-01-09Z',fixture_id(60),fixture_id(40),repeat('4',64)),
  (fixture_id(66),fixture_id(1),fixture_id(2),fixture_id(121),fixture_id(21),'Documento ausente','aberto',
    '2026-02-09Z',fixture_id(61),fixture_id(40),repeat('4',64)),
  (fixture_id(67),fixture_id(1),fixture_id(2),fixture_id(121),fixture_id(21),'Documento ilegível','aberto',
    '2026-02-09Z',fixture_id(61),fixture_id(40),repeat('4',64));

insert into public.tarefas_diligencia values
  (fixture_id(68),fixture_id(1),fixture_id(2),fixture_id(120),fixture_id(20),fixture_id(69),'concluida',fixture_id(65),'aprovada');
insert into public.eventos_auditoria(id_organizacao,id_usuario,evento,entidade,id_entidade,depois,criado_em)
  values(fixture_id(1),fixture_id(5),'SolucaoTarefaDiligenciaRevisada','tarefas_diligencia',fixture_id(68),
    jsonb_build_object('aprovada',true,'id_evidencia',fixture_id(69)),'2026-01-10Z');

insert into public.contestacoes values
  (fixture_id(70),fixture_id(1),fixture_id(2),fixture_id(120),fixture_id(20),fixture_id(65),1,'aprovada',repeat('a',64),fixture_id(5),'2026-01-11Z'),
  (fixture_id(71),fixture_id(1),fixture_id(2),fixture_id(121),fixture_id(21),fixture_id(66),2,'aprovada',repeat('b',64),fixture_id(5),'2026-02-10Z');
insert into public.apresentacoes_contratante(id,id_organizacao,id_contrato,id_competencia,id_pacote,
  numero_rodada,tipo,idempotency_key,apresentado_por,apresentado_em) values
  (fixture_id(72),fixture_id(1),fixture_id(2),fixture_id(120),fixture_id(74),2,'reapresentacao','sinais-a',fixture_id(5),'2026-01-12Z'),
  (fixture_id(73),fixture_id(1),fixture_id(2),fixture_id(121),fixture_id(75),2,'reapresentacao','sinais-b',fixture_id(5),'2026-02-11Z');
insert into public.itens_pacote_competencia values
  (fixture_id(1),fixture_id(2),fixture_id(120),fixture_id(74),'contestacao',fixture_id(70),fixture_id(70),repeat('a',64),1,'{}'),
  (fixture_id(1),fixture_id(2),fixture_id(121),fixture_id(75),'contestacao',fixture_id(71),fixture_id(71),repeat('b',64),1,'{}');
insert into public.desfechos_apontamentos values
  (fixture_id(76),fixture_id(1),fixture_id(2),fixture_id(120),fixture_id(65),fixture_id(70),'contestacao_aceita','2026-01-13Z'),
  (fixture_id(77),fixture_id(1),fixture_id(2),fixture_id(121),fixture_id(66),fixture_id(71),'contestacao_rejeitada','2026-02-12Z');
