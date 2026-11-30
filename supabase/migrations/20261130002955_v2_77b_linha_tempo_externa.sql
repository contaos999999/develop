begin;

create function public.listar_linha_tempo_externa_v2(
  p_id_competencia uuid,
  p_limite integer default 25,
  p_cursor_instante timestamptz default null,
  p_cursor_tipo text default null,
  p_cursor_id uuid default null
)
returns jsonb
language plpgsql stable security invoker set search_path=''
as $$
declare v public.competencias%rowtype; v_resultado jsonb;
begin
  if auth.uid() is null or not privado.sessao_usuario_ativa() then
    raise exception using errcode='42501', message='Sua sessão não está ativa.';
  end if;
  select * into v from public.competencias where id=p_id_competencia;
  if not found or not privado.usuario_tem_acesso_contrato(v.id_contrato) then
    raise exception using errcode='42501', message='Você não pode consultar a linha do tempo desta competência.';
  end if;
  if p_limite is null or p_limite not between 1 and 100
     or num_nonnulls(p_cursor_instante,p_cursor_tipo,p_cursor_id) not in (0,3)
     or (p_cursor_tipo is not null and p_cursor_tipo not in
        ('apresentacao','reapresentacao','parecer','decisao_externa','rodada','contestacao_apresentada','desfecho')) then
    raise exception using errcode='PT400', message='Parâmetros de paginação inválidos.';
  end if;

  -- A invocadora continua sujeita ao RBAC e às políticas RLS de cada fonte.
  -- A falta de uma relação explícita não autoriza inferência por data ou texto.
  with apresentacoes as (
    select a.id,a.tipo,a.apresentado_em,a.id_pacote,a.numero_rodada
    from public.apresentacoes_contratante a
    where (a.id_organizacao,a.id_contrato,a.id_competencia)=(v.id_organizacao,v.id_contrato,v.id)
  ), rodadas as (
    select c.id,c.recebido_em,c.numero_rodada,c.status
    from public.ciclos_diligencia c
    where (c.id_organizacao,c.id_contrato,c.id_competencia)=(v.id_organizacao,v.id_contrato,v.id)
  ), eventos as (
    select a.id, a.apresentado_em as ocorrido_em, a.tipo,
      a.id as id_apresentacao, null::uuid as id_ciclo, null::uuid as id_parecer,
      null::uuid as id_apontamento, null::uuid as id_contestacao,
      a.numero_rodada, null::text as resultado, true as vinculo_confirmado
    from apresentacoes a
    union all
    select c.id,c.recebido_em,'rodada',null,c.id,null,null,null,c.numero_rodada,c.status,true
    from rodadas c
    union all
    select p.id,p.recebido_em,case when p.parecer_final_favoravel then 'decisao_externa' else 'parecer' end,
      a.id,r.id,p.id,null,null,coalesce(r.numero_rodada,a.numero_rodada),p.resultado_geral,a.id is not null
    from public.pareceres_contratante p
    left join apresentacoes a on a.id=p.id_apresentacao
    left join rodadas r on r.id=p.id_ciclo
    where (p.id_organizacao,p.id_contrato,p.id_competencia)=(v.id_organizacao,v.id_contrato,v.id)
    union all
    select item.id,a.apresentado_em,'contestacao_apresentada',
      a.id,r.id,null,c.id_apontamento,c.id,a.numero_rodada,null,true
    from apresentacoes a
    join public.itens_pacote_competencia item on item.id_pacote=a.id_pacote and item.entidade_tipo='contestacao'
    join public.contestacoes c on c.id=item.versao_id and c.id=item.entidade_id and c.hash=item.hash
    join rodadas r on r.id=c.id_ciclo
    where (item.id_organizacao,item.id_contrato,item.id_competencia)=(v.id_organizacao,v.id_contrato,v.id)
      and (c.id_organizacao,c.id_contrato,c.id_competencia)=(v.id_organizacao,v.id_contrato,v.id)
    union all
    select d.id,d.criado_em,'desfecho',null,r.id,null,d.id_apontamento,c.id,
      r.numero_rodada,d.tipo_desfecho,c.id is not null
    from public.desfechos_apontamentos d
    left join public.contestacoes c on c.id=d.id_contestacao and c.id_apontamento=d.id_apontamento
      and (c.id_organizacao,c.id_contrato,c.id_competencia)=(v.id_organizacao,v.id_contrato,v.id)
    left join rodadas r on r.id=c.id_ciclo
    where (d.id_organizacao,d.id_contrato,d.id_competencia)=(v.id_organizacao,v.id_contrato,v.id)
  ), pagina as (
    select * from eventos e where p_cursor_id is null
      or (e.ocorrido_em,e.tipo,e.id)<(p_cursor_instante,p_cursor_tipo,p_cursor_id)
    order by ocorrido_em desc,tipo desc,id desc
    limit p_limite+1
  ), numerada as (
    select p,row_number() over(order by ocorrido_em desc,tipo desc,id desc) as posicao
    from pagina p
  )
  select jsonb_build_object(
   'id_competencia',v.id,'id_organizacao',v.id_organizacao,'id_contrato',v.id_contrato,
   'itens',coalesce(jsonb_agg(to_jsonb(p) order by posicao) filter(where posicao<=p_limite),'[]'::jsonb),
   'proximo_cursor',case when count(*)>p_limite then
     (jsonb_agg(jsonb_build_object('instante',(p).ocorrido_em,'tipo',(p).tipo,'id',(p).id))
      filter(where posicao=p_limite))->0 end
  ) into v_resultado from numerada;
  return v_resultado;
end;
$$;

revoke all on function public.listar_linha_tempo_externa_v2(uuid,integer,timestamptz,text,uuid)
 from public,anon,service_role;
grant execute on function public.listar_linha_tempo_externa_v2(uuid,integer,timestamptz,text,uuid)
 to authenticated;

commit;
