select set_config('fixture.actor',fixture_id(5)::text,false);

do $$
declare
  c uuid:=fixture_id(201);
  apresentacao uuid;
  pacote uuid;
  manifesto jsonb;
  trilha jsonb;
  hash_legado text;
begin
  apresentacao:=privado.registrar_apresentacao(c,'fixture-77b','PROTOCOLO-77B','Portal',fixture_id(40));
  select a.id_pacote into strict pacote from public.apresentacoes_contratante a where a.id=apresentacao;
  select jsonb_agg(jsonb_build_object('tipo',i.entidade_tipo,'entidade_id',i.entidade_id,
    'versao_id',i.versao_id,'hash',i.hash,'metadados',i.metadados) order by i.ordem)
  into manifesto from public.itens_pacote_competencia i
  where i.id_pacote=pacote and (i.id_organizacao,i.id_contrato,i.id_competencia)=(fixture_id(1),fixture_id(2),c);
  if jsonb_array_length(manifesto) is distinct from 2
     or manifesto#>>'{0,tipo}' is distinct from 'documento_competencia'
     or manifesto#>>'{0,versao_id}' is distinct from fixture_id(204)::text
     or manifesto#>>'{1,tipo}' is distinct from 'parecer_interno'
     or manifesto#>>'{1,versao_id}' is distinct from fixture_id(206)::text then
    raise exception 'MANIFESTO_VERSOES_EXATAS';
  end if;
  select e.depois into strict trilha from public.eventos_auditoria e
  where e.id_entidade=apresentacao and e.evento='ApresentacaoRegistrada';
  if trilha->>'id_aprovacao' is distinct from fixture_id(207)::text
     or trilha->>'id_execucao_analise' is distinct from fixture_id(208)::text
     or trilha->>'hash_manifesto' is distinct from encode(extensions.digest(manifesto::text,'sha256'),'hex') then
    raise exception 'MANIFESTO_TRILHA_VERIFICAVEL';
  end if;
  hash_legado:=encode(extensions.digest(repeat('a',64)||'|'||repeat('b',64)||'|'||repeat('d',64),'sha256'),'hex');
  if not exists (select 1 from public.pacotes_competencia p where p.id=pacote
                and p.status='apresentado' and p.hash_pacote=hash_legado) then
    raise exception 'MANIFESTO_COMPATIBILIDADE_PACOTE';
  end if;
  insert into public.versoes_documento values(fixture_id(210),repeat('e',64),fixture_id(1),fixture_id(2),
    null,fixture_id(202),3);
  if privado.registrar_apresentacao(c,'fixture-77b','PROTOCOLO-77B','Portal',fixture_id(40))
     is distinct from apresentacao
     or (select count(*) from public.apresentacoes_contratante a where a.id_competencia=c)<>1
     or (select count(*) from public.eventos_auditoria e where e.id_entidade=apresentacao)<>1
     or not exists (select 1 from public.itens_pacote_competencia
       where id_pacote=pacote and versao_id=fixture_id(204)) then
    raise exception 'MANIFESTO_REPLAY_IMUTAVEL';
  end if;
  begin
    perform privado.registrar_apresentacao(c,'fixture-77b','PROTOCOLO-DIVERGENTE','Portal',fixture_id(40));
    raise exception 'MANIFESTO_CONFLITO_PROTOCOLO';
  exception when sqlstate 'PT409' then null;
  end;
end;
$$;

do $$
begin
  begin
    perform privado.registrar_apresentacao(fixture_id(221),'comprovante-fora',null,null,fixture_id(41));
    raise exception 'MANIFESTO_COMPROVANTE_FORA_DO_ESCOPO';
  exception when insufficient_privilege then null;
  end;
  perform set_config('fixture.rbac_denied','true',true);
  begin
    perform privado.registrar_apresentacao(fixture_id(241),'rbac-negado');
    raise exception 'MANIFESTO_RBAC_NEGADO';
  exception when insufficient_privilege then null;
  end;
  perform set_config('fixture.rbac_denied','false',true);
  update public.aprovacoes set hash_contexto='obsoleto' where id_competencia=fixture_id(261);
  begin
    perform privado.registrar_apresentacao(fixture_id(261),'contexto-obsoleto');
    raise exception 'MANIFESTO_CONTEXTO_ANTIGO';
  exception when raise_exception then
    if position('mudaram após a aprovação' in sqlerrm)=0 then raise; end if;
  end;
  update public.pareceres_internos set aprovado_por=null where id=fixture_id(286);
  begin
    perform privado.registrar_apresentacao(fixture_id(281),'aprovação-sem-autor');
    raise exception 'MANIFESTO_PARECER_NAO_COMPROVADO';
  exception when sqlstate 'PT409' then null;
  end;
  if exists(select 1 from public.pacotes_competencia where id_competencia in (
       fixture_id(221),fixture_id(241),fixture_id(261),fixture_id(281)
  )) then
    raise exception 'MANIFESTO_NEGACAO_EFEITO_PARCIAL';
  end if;
end;
$$;
select 'V2_77B_MANIFESTO_APRESENTACAO_PASS';
