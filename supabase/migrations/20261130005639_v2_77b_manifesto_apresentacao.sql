begin;

create or replace function privado.registrar_apresentacao(
  p_id_competencia uuid,
  p_idempotency_key text,
  p_protocolo text default null::text,
  p_forma_apresentacao text default null::text,
  p_id_comprovante_arquivo uuid default null::uuid
)
returns uuid
language plpgsql
security definer
set search_path=''
as $$
declare
  v_comp public.competencias%rowtype;
  v_existente public.apresentacoes_contratante%rowtype;
  v_aprovacao public.aprovacoes%rowtype;
  v_analise public.execucoes_analise%rowtype;
  v_contexto jsonb;
  v_itens jsonb;
  v_escopo_valido boolean;
  v_pacote uuid;
  v_apresentacao uuid;
  v_numero integer;
  v_hash_contexto text;
  v_hash_pacote text;
  v_hash_manifesto text;
begin
  if auth.uid() is null or not privado.sessao_usuario_ativa() then
    raise exception using errcode='42501',message='Sua sessão não está ativa.';
  end if;
  if p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 1 and 200 then
    raise exception using errcode='PT400',message='Informe uma chave de apresentação válida.';
  end if;
  select * into v_comp from public.competencias where id=p_id_competencia for update;
  if not found or not privado.usuario_tem_acesso_contrato(v_comp.id_contrato)
     or not privado.usuario_possui_perfil(v_comp.id_organizacao,
       array['administrador','gestor_contrato','prestacao_contas','direcao_aprovador']::text[]) then
    raise exception using errcode='42501',message='Você não possui acesso à apresentação desta competência.';
  end if;
  perform privado.exigir_permissao_rbac(v_comp.id_organizacao,'apresentacoes','apresentar',v_comp.id_contrato);

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_comp.id_organizacao::text || ':apresentacao:' || p_idempotency_key,0)
  );
  select * into v_existente from public.apresentacoes_contratante
  where id_organizacao=v_comp.id_organizacao and idempotency_key=p_idempotency_key;
  if found then
    if (v_existente.id_contrato,v_existente.id_competencia,v_existente.tipo,v_existente.apresentado_por,
        v_existente.protocolo,v_existente.forma_apresentacao,v_existente.id_comprovante_arquivo)
       is distinct from (v_comp.id_contrato,v_comp.id,'apresentacao'::text,auth.uid(),p_protocolo,
         p_forma_apresentacao,p_id_comprovante_arquivo) then
      raise exception using errcode='PT409',message='A chave informada pertence a outra intenção de apresentação.';
    end if;
    return v_existente.id;
  end if;
  if v_comp.situacao <> 'pode_apresentar_contratante' then
    raise exception 'Competência não liberada para apresentação.';
  end if;
  if p_id_comprovante_arquivo is not null then
    perform 1 from public.arquivos a
    where a.id=p_id_comprovante_arquivo and a.id_organizacao=v_comp.id_organizacao
      and a.id_contrato=v_comp.id_contrato and a.status_seguranca='aprovado'
    for share of a;
    if not found then
      raise exception using errcode='42501',message='O comprovante não está autorizado para este contrato.';
    end if;
  end if;

  -- O manifesto usa as mesmas versões lidas no contexto aprovado, sem reler a versão mais nova.
  v_contexto:=privado.snapshot_contexto_competencia(v_comp.id);
  v_hash_contexto:=encode(extensions.digest(v_contexto::text,'sha256'),'hex');
  select a.* into v_aprovacao from public.aprovacoes a
  where (a.id_organizacao,a.id_contrato,a.id_competencia)=(v_comp.id_organizacao,v_comp.id_contrato,v_comp.id)
    and a.tipo='apresentacao' and a.status='aprovada'
  order by a.criado_em desc,a.id desc limit 1;
  if v_aprovacao.hash_contexto is null then raise exception 'Aprovação humana ausente.'; end if;
  if v_aprovacao.hash_contexto is distinct from v_hash_contexto then
    raise exception 'Os documentos ou dados mudaram após a aprovação. Execute nova análise e nova aprovação antes de apresentar.';
  end if;
  select e.* into v_analise from public.execucoes_analise e
  where (e.id_organizacao,e.id_contrato,e.id_competencia)=(v_comp.id_organizacao,v_comp.id_contrato,v_comp.id)
    and e.status='concluida' and e.tipo in ('completa','reanálise')
  order by e.concluida_em desc nulls last,e.criado_em desc,e.id desc limit 1;
  if v_analise.hash_entrada is distinct from v_hash_contexto then
    raise exception 'A análise concluída não corresponde mais aos documentos e dados atuais. Execute nova análise antes de apresentar.';
  end if;

  with itens as (
    select 'documento_competencia'::text as tipo,
      (item#>>'{documento,id}')::uuid as entidade_id,(item#>>'{versao,id}')::uuid as versao_id,
      item#>>'{versao,hash}' as hash,
      jsonb_build_object('numero_versao',(item#>>'{versao,numero_versao}')::integer) as metadados,
      (item#>>'{documento,id_organizacao}',item#>>'{documento,id_contrato}',item#>>'{documento,id_competencia}') =
        (v_comp.id_organizacao::text,v_comp.id_contrato::text,v_comp.id::text)
        and (item#>>'{versao,id_organizacao}',item#>>'{versao,id_contrato}',item#>>'{versao,id_documento_competencia}') =
            (v_comp.id_organizacao::text,v_comp.id_contrato::text,item#>>'{documento,id}') as valido,
      item#>>'{documento,tipo}' as ordem_documento
    from jsonb_array_elements(v_contexto->'documentos') as snapshot(item)
    union all
    select 'parecer_interno',p.id,p.id,p.hash,jsonb_build_object('numero_versao',p.versao),
      (p.id_organizacao,p.id_contrato)=(v_comp.id_organizacao,v_comp.id_contrato)
        and p.aprovado_por is not null and p.aprovado_em is not null,
      null::text
    from public.pareceres_internos p
    where p.id_competencia=v_comp.id and p.status='aprovado'
  )
  select coalesce(jsonb_agg(jsonb_build_object('tipo',tipo,'entidade_id',entidade_id,'versao_id',versao_id,
      'hash',hash,'metadados',metadados) order by tipo,ordem_documento,entidade_id,versao_id),'[]'::jsonb),
    coalesce(bool_and(coalesce(valido,false) and entidade_id is not null and versao_id is not null
      and nullif(btrim(hash),'') is not null),true)
  into v_itens,v_escopo_valido from itens;
  if not v_escopo_valido or not exists (
    select 1 from jsonb_array_elements(v_itens) as itens(item) where item->>'tipo'='parecer_interno'
  ) then
    raise exception using errcode='PT409',message='O pacote não possui um parecer aprovado ou contém itens sem vínculo verificável.';
  end if;
  v_hash_manifesto:=encode(extensions.digest(v_itens::text,'sha256'),'hex');

  -- O hash agregado existente continua disponível aos consumidores do protocolo.
  select encode(extensions.digest(string_agg(x.hash,'|' order by x.id::text),'sha256'),'hex')
  into v_hash_pacote from (
    select vd.id,vd.hash from public.versoes_documento vd
    join public.documentos_competencia dc on dc.id=vd.id_documento_competencia
    where dc.id_competencia=v_comp.id and dc.situacao='ativo'
    union all
    select (item->>'entidade_id')::uuid,item->>'hash'
    from jsonb_array_elements(v_itens) as itens(item) where item->>'tipo'='parecer_interno'
  ) x;
  v_hash_pacote:=coalesce(v_hash_pacote,encode(extensions.digest(v_comp.id::text,'sha256'),'hex'));
  select coalesce(max(numero),0)+1 into v_numero from public.pacotes_competencia
  where id_competencia=v_comp.id and tipo='apresentacao';

  insert into public.pacotes_competencia(id_organizacao,id_contrato,id_competencia,numero,tipo,status,
    hash_pacote,criado_por,congelado_em)
  values(v_comp.id_organizacao,v_comp.id_contrato,v_comp.id,v_numero,'apresentacao','apresentado',
    v_hash_pacote,auth.uid(),now()) returning id into v_pacote;
  insert into public.itens_pacote_competencia(id_organizacao,id_contrato,id_competencia,id_pacote,
    entidade_tipo,entidade_id,versao_id,hash,ordem,metadados)
  select v_comp.id_organizacao,v_comp.id_contrato,v_comp.id,v_pacote,item->>'tipo',
    (item->>'entidade_id')::uuid,(item->>'versao_id')::uuid,item->>'hash',ordem,item->'metadados'
  from jsonb_array_elements(v_itens) with ordinality as manifesto(item,ordem);

  insert into public.apresentacoes_contratante(id_organizacao,id_contrato,id_competencia,id_pacote,numero_rodada,
    tipo,protocolo,forma_apresentacao,id_comprovante_arquivo,idempotency_key,apresentado_por)
  values(v_comp.id_organizacao,v_comp.id_contrato,v_comp.id,v_pacote,1,'apresentacao',p_protocolo,
    p_forma_apresentacao,p_id_comprovante_arquivo,p_idempotency_key,auth.uid()) returning id into v_apresentacao;
  update public.competencias set situacao='aguardando_contratante',versao_pacote_atual=v_numero where id=v_comp.id;
  perform privado.registrar_evento_auditoria(v_comp.id_organizacao,'ApresentacaoRegistrada','apresentacoes_contratante',
    v_apresentacao,null,jsonb_build_object('id_competencia',v_comp.id,'id_pacote',v_pacote,
      'protocolo',p_protocolo,'hash_contexto',v_hash_contexto,'id_aprovacao',v_aprovacao.id,
      'id_execucao_analise',v_analise.id,'manifesto_versao',1,'hash_manifesto',v_hash_manifesto));
  return v_apresentacao;
end;
$$;

commit;
