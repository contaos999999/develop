begin;

create function public.confirmar_origem_apontamento_v2(
  p_id_apontamento uuid, p_id_requisito uuid, p_fundamento text
) returns uuid
language plpgsql security definer set search_path=''
as $$
declare
  item public.apontamentos_contratante%rowtype;
  requisito public.requisitos_competencia%rowtype;
  vinculo jsonb;
  anterior record;
begin
  if auth.uid() is null or not privado.sessao_usuario_ativa() then
    raise exception using errcode='42501',message='Sua sessão não está ativa.';
  end if;
  select * into item from public.apontamentos_contratante a where a.id=p_id_apontamento for update;
  if not found or not privado.usuario_tem_acesso_contrato(item.id_contrato)
     or not privado.v247_pode_revisar(item.id_organizacao) then
    raise exception using errcode='42501',message='Você não possui acesso à confirmação desta origem.';
  end if;
  if nullif(btrim(p_fundamento),'') is null or length(btrim(p_fundamento))>2000 then
    raise exception using errcode='PT400',message='Informe um fundamento com até 2.000 caracteres.';
  end if;
  select * into requisito from public.requisitos_competencia r where r.id=p_id_requisito
    and (r.id_organizacao,r.id_contrato,r.id_competencia)=(item.id_organizacao,item.id_contrato,item.id_competencia)
    and r.origem_id is not null and nullif(btrim(r.origem_versao),'') is not null and r.origem_tipo<>'manual';
  if not found then
    raise exception using errcode='42501',message='O requisito versionado não está disponível nesta competência.';
  end if;
  if not exists (
    select 1 from public.pareceres_contratante p join public.arquivos f on f.id=p.id_arquivo
    where p.id=item.id_parecer_origem and p.id_ciclo=item.id_ciclo
      and (p.id_organizacao,p.id_contrato,p.id_competencia)=(item.id_organizacao,item.id_contrato,item.id_competencia)
      and (f.id_organizacao,f.id_contrato)=(item.id_organizacao,item.id_contrato)
      and f.id=item.id_arquivo_origem and f.sha256=item.sha256_arquivo_origem and f.status_seguranca='aprovado'
  ) then
    raise exception using errcode='PT409',message='O apontamento não possui parecer de origem verificável.';
  end if;
  vinculo:=jsonb_build_object(
    'id_contrato',item.id_contrato,'id_competencia',item.id_competencia,
    'id_parecer',item.id_parecer_origem,'id_arquivo',item.id_arquivo_origem,
    'sha256_arquivo',item.sha256_arquivo_origem,'id_requisito',requisito.id,
    'origem_tipo',requisito.origem_tipo,'origem_id',requisito.origem_id,'origem_versao',requisito.origem_versao,
    'hash_requisito',requisito.hash_snapshot,'fundamento',btrim(p_fundamento)
  );
  select e.id,e.depois,e.id_usuario into anterior from public.eventos_auditoria e
  where e.id_organizacao=item.id_organizacao and e.entidade='apontamentos_contratante'
    and e.id_entidade=item.id and e.evento='OrigemNormativaApontamentoConfirmadaV2'
  order by e.criado_em desc,e.id desc limit 1;
  if anterior.depois=vinculo and anterior.id_usuario=auth.uid() then
    return anterior.id;
  end if;
  return privado.registrar_evento_auditoria(item.id_organizacao,'OrigemNormativaApontamentoConfirmadaV2',
    'apontamentos_contratante',item.id,anterior.depois,vinculo);
end;
$$;
revoke all on function public.confirmar_origem_apontamento_v2(uuid,uuid,text) from public,anon,service_role;
grant execute on function public.confirmar_origem_apontamento_v2(uuid,uuid,text) to authenticated;

create function public.obter_sinais_historicos_apontamento_v2(
  p_id_apontamento uuid, p_limite integer default 15
) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare
  novo public.apontamentos_contratante%rowtype;
  origem record;
  sinais jsonb;
  pode_confirmar boolean;
begin
  if auth.uid() is null or not privado.sessao_usuario_ativa() then
    raise exception using errcode='42501',message='Sua sessão não está ativa.';
  end if;
  select a.* into novo from public.apontamentos_contratante a where a.id=p_id_apontamento
    and privado.usuario_tem_acesso_contrato(a.id_contrato);
  if not found then
    raise exception using errcode='42501',message='Você não possui acesso ao histórico deste apontamento.';
  end if;
  perform privado.exigir_permissao_rbac(novo.id_organizacao,'competencias','consultar',novo.id_contrato);
  if p_limite is null or p_limite not between 1 and 30 then
    raise exception using errcode='PT400',message='Informe um limite de 1 a 30 sinais.';
  end if;
  select e.id,e.depois into origem from public.eventos_auditoria e
  where e.id_organizacao=novo.id_organizacao and e.entidade='apontamentos_contratante'
    and e.id_entidade=novo.id and e.evento='OrigemNormativaApontamentoConfirmadaV2'
  order by e.criado_em desc,e.id desc limit 1;
  pode_confirmar:=privado.v247_pode_revisar(novo.id_organizacao) and novo.id_parecer_origem is not null;
  if origem.id is null then
    return jsonb_build_object('id_apontamento',novo.id,'id_organizacao',novo.id_organizacao,
      'id_contrato',novo.id_contrato,'id_competencia',novo.id_competencia,
      'pode_confirmar_origem',pode_confirmar,'id_vinculo_atual',null,
      'status','aguarda_origem','sinais','[]'::jsonb);
  end if;

  with anteriores as (
    select a.id,a.id_competencia,a.id_ciclo,a.status,c.competencia_referencia,
      vinculo.id as id_vinculo,vinculo.depois as origem_anterior
    from public.competencias atual
    join public.competencias c on (c.id_organizacao,c.id_contrato)=(atual.id_organizacao,atual.id_contrato)
       and c.competencia_referencia<atual.competencia_referencia
    join public.apontamentos_contratante a on (a.id_organizacao,a.id_contrato,a.id_competencia)=
      (c.id_organizacao,c.id_contrato,c.id)
    join lateral (
      select e.id,e.depois from public.eventos_auditoria e where e.id_organizacao=novo.id_organizacao
        and e.entidade='apontamentos_contratante' and e.id_entidade=a.id
        and e.evento='OrigemNormativaApontamentoConfirmadaV2'
      order by e.criado_em desc,e.id desc limit 1
    ) vinculo on true
    where (atual.id_organizacao,atual.id_contrato,atual.id)=(novo.id_organizacao,novo.id_contrato,novo.id_competencia)
      and a.criado_em<novo.criado_em
      and lower(btrim(a.descricao))=lower(btrim(novo.descricao))
      and (vinculo.depois->>'origem_tipo',vinculo.depois->>'origem_id',vinculo.depois->>'origem_versao')=
          (origem.depois->>'origem_tipo',origem.depois->>'origem_id',origem.depois->>'origem_versao')
  ), alvos as (
    select id,id_competencia from anteriores
    union all select novo.id,novo.id_competencia
  ), decisoes_oficiais as (
    select distinct on (alvo.id) alvo.id,d.id as id_decisao,d.tipo_desfecho,d.criado_em,
      ct.id as id_contestacao,ct.versao,ap.id as id_apresentacao
    from alvos alvo
    join public.desfechos_apontamentos d on (d.id_organizacao,d.id_contrato,d.id_competencia,d.id_apontamento)=
      (novo.id_organizacao,novo.id_contrato,alvo.id_competencia,alvo.id)
    join public.contestacoes ct on (ct.id_organizacao,ct.id_contrato,ct.id_competencia,ct.id_apontamento,ct.id)=
      (d.id_organizacao,d.id_contrato,d.id_competencia,d.id_apontamento,d.id_contestacao)
    join public.itens_pacote_competencia i on (i.id_organizacao,i.id_contrato,i.id_competencia)=
      (ct.id_organizacao,ct.id_contrato,ct.id_competencia) and i.entidade_tipo='contestacao'
      and i.entidade_id=ct.id and i.versao_id=ct.id and i.hash=ct.hash
    join public.apresentacoes_contratante ap on (ap.id_organizacao,ap.id_contrato,ap.id_competencia,ap.id_pacote)=
      (i.id_organizacao,i.id_contrato,i.id_competencia,i.id_pacote)
      and ap.tipo='reapresentacao' and ap.apresentado_em<=d.criado_em
    where d.tipo_desfecho in ('contestacao_aceita','contestacao_parcialmente_aceita','contestacao_rejeitada')
    order by alvo.id,d.criado_em desc,d.id desc,ap.apresentado_em desc,ap.id desc
  ), revisoes as (
    select a.id,max(prova.resolvida_em) as resolvida_em
    from anteriores a
    join public.tarefas_diligencia t on (t.id_organizacao,t.id_contrato,t.id_competencia,t.id_ciclo,t.id_apontamento)=
      (novo.id_organizacao,novo.id_contrato,a.id_competencia,a.id_ciclo,a.id)
    left join lateral (
      select max(e.criado_em) as resolvida_em from public.eventos_auditoria e
      where e.id_organizacao=novo.id_organizacao and e.entidade='tarefas_diligencia'
        and e.id_entidade=t.id and e.evento='SolucaoTarefaDiligenciaRevisada'
        and e.depois->'aprovada'='true'::jsonb
        and e.depois->>'id_evidencia'=t.id_evidencia_versao_documento::text
    ) prova on true
    where a.status in ('resolvido','encerrado') and t.status<>'cancelada'
    group by a.id
    having bool_and(t.status='concluida' and t.validacao_solucao='aprovada' and prova.resolvida_em is not null)
      and max(prova.resolvida_em)<novo.criado_em
  ), candidatos as (
    select 'reincidencia'::text as tipo,a.id,a.id_competencia,a.id_ciclo,a.id_vinculo,a.competencia_referencia,
      a.origem_anterior->>'id_parecer' as id_parecer_anterior,
      jsonb_build_object('solucao_validada_em',r.resolvida_em) as evidencias
    from anteriores a join revisoes r on r.id=a.id
    union all
    select 'mudanca_entendimento',a.id,a.id_competencia,a.id_ciclo,a.id_vinculo,a.competencia_referencia,
      a.origem_anterior->>'id_parecer',
      jsonb_build_object('decisao_anterior',to_jsonb(anterior)-'id','decisao_atual',to_jsonb(atual)-'id')
    from anteriores a join decisoes_oficiais anterior on anterior.id=a.id
    join decisoes_oficiais atual on atual.id=novo.id
    where anterior.criado_em<atual.criado_em and anterior.tipo_desfecho<>atual.tipo_desfecho
  ), pagina as (
    select * from candidatos order by competencia_referencia desc,tipo,id limit p_limite
  )
  select coalesce(jsonb_agg(to_jsonb(p) || jsonb_build_object('status','pendente_revisao')
    order by competencia_referencia desc,tipo,id),'[]'::jsonb)
  into sinais from pagina p;

  return jsonb_build_object('id_apontamento',novo.id,'id_organizacao',novo.id_organizacao,
    'id_contrato',novo.id_contrato,'id_competencia',novo.id_competencia,
    'pode_confirmar_origem',pode_confirmar,
    'id_vinculo_atual',origem.id,'id_parecer_atual',origem.depois->>'id_parecer',
    'status','avaliado','sinais',sinais);
end;
$$;
revoke all on function public.obter_sinais_historicos_apontamento_v2(uuid,integer) from public,anon,service_role;
grant execute on function public.obter_sinais_historicos_apontamento_v2(uuid,integer) to authenticated;

create function public.encaminhar_sinal_historico_v2(
  p_id_apontamento uuid, p_id_apontamento_anterior uuid, p_tipo text
) returns uuid
language plpgsql security definer set search_path=''
as $$
declare
  leitura jsonb;
  sinal jsonb;
  v_fonte jsonb;
  org uuid;
  contrato uuid;
  candidata uuid;
begin
  leitura:=public.obter_sinais_historicos_apontamento_v2(p_id_apontamento,30);
  org:=(leitura->>'id_organizacao')::uuid;
  contrato:=(leitura->>'id_contrato')::uuid;
  if not privado.v247_pode_revisar(org) then
    raise exception using errcode='42501',message='Você não pode encaminhar sinais históricos para revisão.';
  end if;
  select item into sinal from jsonb_array_elements(leitura->'sinais') as sinais(item)
    where item->>'id'=p_id_apontamento_anterior::text and item->>'tipo'=p_tipo;
  if not found then
    raise exception using errcode='PT409',message='O sinal não possui origem verificável para revisão.';
  end if;
  v_fonte:=jsonb_build_object('id_vinculo_atual',leitura->>'id_vinculo_atual',
    'id_parecer_atual',leitura->>'id_parecer_atual','sinal',sinal);
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    p_id_apontamento::text || ':revisao_historica:' || p_id_apontamento_anterior::text || ':' || p_tipo,0
  ));
  select r.id into candidata from public.regras_candidatas r
  where (r.id_organizacao,r.id_contrato,r.origem_id)=(org,contrato,p_id_apontamento)
    and r.origem_tipo='sinal_historico_v2' and r.fonte=v_fonte
  order by r.criado_em,r.id limit 1;
  if found then return candidata; end if;
  insert into public.regras_candidatas(id_organizacao,id_contrato,origem_tipo,origem_id,descricao,
    fonte,efeito_proposto,status,criado_por)
  values(org,contrato,'sinal_historico_v2',p_id_apontamento,
    case p_tipo when 'mudanca_entendimento' then 'Revisar possível mudança de entendimento do contratante'
      else 'Revisar possível reincidência de falha já tratada' end,
    v_fonte,'informativo','em_revisao',auth.uid()) returning id into candidata;
  perform privado.registrar_evento_auditoria(org,'SinalHistoricoEncaminhadoV2','regras_candidatas',candidata,
    null,jsonb_build_object('id_contrato',contrato,'id_apontamento',p_id_apontamento,
      'id_apontamento_anterior',p_id_apontamento_anterior,'tipo',p_tipo,'id_vinculo_atual',leitura->>'id_vinculo_atual'));
  return candidata;
end;
$$;
revoke all on function public.encaminhar_sinal_historico_v2(uuid,uuid,text) from public,anon,service_role;
grant execute on function public.encaminhar_sinal_historico_v2(uuid,uuid,text) to authenticated;

commit;
