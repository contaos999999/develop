select fixture_rodada(29,1,2);
select fixture_rodada(30,1,2);
select fixture_rodada(31,1,2);
insert into public.apontamentos_contratante values
  (fixture_id(201),fixture_id(1),fixture_id(2),fixture_id(129),fixture_id(29)),
  (fixture_id(202),fixture_id(1),fixture_id(2),fixture_id(130),fixture_id(30));
insert into public.contestacoes values
  (fixture_id(211),fixture_id(1),fixture_id(2),fixture_id(129),fixture_id(29),fixture_id(201),1,'substituida','antigo',fixture_id(8),now()),
  (fixture_id(212),fixture_id(1),fixture_id(2),fixture_id(129),fixture_id(29),fixture_id(201),2,'aprovada','contestacao',fixture_id(8),now()),
  (fixture_id(213),fixture_id(1),fixture_id(2),fixture_id(129),fixture_id(29),fixture_id(201),3,'rascunho','rascunho',null,null),
  (fixture_id(214),fixture_id(1),fixture_id(3),fixture_id(130),fixture_id(30),fixture_id(202),1,'aprovada','outro-contrato',fixture_id(8),now());
insert into public.documentos_competencia values
  (fixture_id(217),fixture_id(1),fixture_id(2),fixture_id(129));
insert into public.versoes_documento values
  (fixture_id(221),'evidencia',fixture_id(1),fixture_id(2),null,fixture_id(217));
insert into public.tarefas_diligencia values
  (fixture_id(231),fixture_id(1),fixture_id(2),fixture_id(129),fixture_id(29),fixture_id(221),'concluida'),
  (fixture_id(232),fixture_id(1),fixture_id(2),fixture_id(129),fixture_id(29),fixture_id(221),'pendente'),
  (fixture_id(233),fixture_id(1),fixture_id(2),fixture_id(131),fixture_id(31),fixture_id(221),'concluida');
select set_config('fixture.actor',fixture_id(8)::text,false);

do $$
declare v_apres uuid; v_pacote uuid; v_hash text; v_manifesto jsonb;
begin
  v_apres:=public.registrar_reapresentacao(fixture_id(29),'manifesto','P-29','eletronica',null);
  select a.id_pacote,p.hash_pacote into strict v_pacote,v_hash
  from public.apresentacoes_contratante a join public.pacotes_competencia p on p.id=a.id_pacote
  where a.id=v_apres;
  if v_hash is distinct from encode(extensions.digest('contestacao|evidencia','sha256'),'hex') then
    raise exception 'O hash anterior do pacote mudou';
  end if;
  if (select count(*) from public.itens_pacote_competencia where id_pacote=v_pacote) <> 2
     or not exists(select 1 from public.itens_pacote_competencia where id_pacote=v_pacote
       and entidade_tipo='contestacao' and entidade_id=fixture_id(212) and versao_id=fixture_id(212)
       and metadados->>'numero_versao'='2' and metadados->>'id_apontamento'=fixture_id(201)::text and ordem=1)
     or not exists(select 1 from public.itens_pacote_competencia where id_pacote=v_pacote
       and entidade_tipo='tarefa_evidencia' and entidade_id=fixture_id(231) and versao_id=fixture_id(221) and ordem=2) then
    raise exception 'V2_77B_RED: versões exatas ausentes do pacote';
  end if;
  select jsonb_agg(jsonb_build_object('tipo',entidade_tipo,'entidade_id',entidade_id,
    'versao_id',versao_id,'hash',hash,'metadados',metadados) order by ordem)
  into v_manifesto from public.itens_pacote_competencia where id_pacote=v_pacote;
  if not exists(
    select 1 from public.eventos_auditoria e join public.pacotes_reapresentacao r
      on r.id=(e.depois->>'id_pacote_reapresentacao')::uuid
    where e.id_entidade=v_apres and (e.depois->>'id_pacote_competencia')::uuid=v_pacote
      and r.snapshot->>'manifesto_versao'='1' and r.snapshot->>'itens_manifesto'='2'
      and r.snapshot->>'hash_manifesto'=encode(extensions.digest(v_manifesto::text,'sha256'),'hex')
      and r.snapshot->>'hash_manifesto'=e.depois->>'hash_manifesto'
  ) then raise exception 'O manifesto deve ser verificável pela auditoria'; end if;
  update public.contestacoes set status_aprovacao='substituida' where id=fixture_id(212);
  if v_apres is distinct from public.registrar_reapresentacao(fixture_id(29),'manifesto','P-29','eletronica',null)
     or (select count(*) from public.itens_pacote_competencia where id_pacote=v_pacote) <> 2 then
    raise exception 'Replay deve manter o manifesto congelado';
  end if;
end
$$;
select fixture_negacao(30,'manifesto-cruzado','P-30',40,'PT409');
select fixture_negacao(31,'evidencia-cruzada','P-31',40,'PT409');
select 'V2_77B_MANIFESTO_PASS';
