begin;

create function public.obter_dashboard_financeiro_v3(
  p_id_contrato uuid, p_inicio date, p_fim date
) returns jsonb
language plpgsql stable security invoker set search_path=''
as $$
declare
  contrato public.contratos%rowtype;
  resposta jsonb;
begin
  if auth.uid() is null or not privado.sessao_usuario_ativa() then
    raise exception using errcode='42501',message='Sua sessão não está ativa.';
  end if;
  select * into contrato from public.contratos c where c.id=p_id_contrato
    and privado.usuario_tem_acesso_contrato(c.id);
  if not found or privado.usuario_possui_perfil(contrato.id_organizacao,
    array['administrador','gestor_contrato','financeiro','contabilidade','auditor']::text[]) is not true then
    raise exception using errcode='42501',message='Você não possui acesso aos dados financeiros deste contrato.';
  end if;
  if p_inicio is null or p_fim is null or not isfinite(p_inicio) or not isfinite(p_fim) then
    raise exception using errcode='PT400',message='Informe as datas do período financeiro.';
  end if;
  if p_inicio<date '0001-01-01' or p_fim>date '9999-12-31' or p_fim<p_inicio or p_fim-p_inicio>365 then
    raise exception using errcode='PT400',message='Informe um período financeiro de até 366 dias.';
  end if;

  with movimentos as materialized (
    select t.id,t.data,t.descricao,t.tipo,t.valor,t.status_fluxo,t.pre_validada
    from public.transacoes_financeiras t
    where (t.id_organizacao,t.id_contrato)=(contrato.id_organizacao,contrato.id)
      and t.data between p_inicio and p_fim
  ), totais as (
    select tipo,count(*) as quantidade, sum(valor)::text as total_registrado
    from movimentos where status_fluxo<>'cancelada' group by tipo
  ), ultimos as (
    select id,data,descricao,tipo,valor::text as valor,status_fluxo,pre_validada
    from movimentos order by data desc,id desc limit 12
  ), conciliacoes as (
    select c.id,c.periodo,c.tipo,c.status,c.saldo_origem::text as saldo_origem,
      c.saldo_contaos::text as saldo_contaos,c.diferenca::text as diferenca
    from public.conciliacoes c where (c.id_organizacao,c.id_contrato)=(contrato.id_organizacao,contrato.id)
      and c.periodo between p_inicio and p_fim
    order by c.periodo desc,c.id desc limit 6
  ), alertas as (
    select a.severidade,count(*) as quantidade
    from public.alertas_preventivos a
    where (a.id_organizacao,a.id_contrato)=(contrato.id_organizacao,contrato.id)
      and a.status in ('aberto','em_tratamento')
    group by a.severidade
  ), importacoes as (
    select i.id,i.status,i.criado_em,i.total_importado,i.total_rejeitado
    from public.importacoes_financeiras i
    where (i.id_organizacao,i.id_contrato)=(contrato.id_organizacao,contrato.id)
    order by i.criado_em desc,i.id desc limit 6
  )
  select jsonb_build_object(
    'id_organizacao',contrato.id_organizacao,'id_contrato',contrato.id,
    'inicio',p_inicio,'fim',p_fim,
    'quantidade_movimentos',(select count(*) from movimentos),
    'totais_por_tipo',coalesce((select jsonb_agg(to_jsonb(t) order by t.tipo) from totais t),'[]'::jsonb),
    'ultimos_movimentos',coalesce((select jsonb_agg(to_jsonb(u) order by u.data desc,u.id desc) from ultimos u),'[]'::jsonb),
    'conciliacoes',coalesce((select jsonb_agg(to_jsonb(c) order by c.periodo desc,c.id desc) from conciliacoes c),'[]'::jsonb),
    'alertas_em_aberto',coalesce((select jsonb_agg(to_jsonb(a) order by a.severidade) from alertas a),'[]'::jsonb),
    'importacoes_recentes',coalesce((select jsonb_agg(to_jsonb(i) order by i.criado_em desc,i.id desc) from importacoes i),'[]'::jsonb)
  ) into resposta;
  return resposta;
end;
$$;
revoke all on function public.obter_dashboard_financeiro_v3(uuid,date,date) from public,anon,service_role;
grant execute on function public.obter_dashboard_financeiro_v3(uuid,date,date) to authenticated;

commit;
