do $$
declare
  origem uuid;
  resultado jsonb;
  proposta uuid;
begin
  if public.obter_sinais_historicos_apontamento_v2(fixture_id(66))->>'status' is distinct from 'aguarda_origem' then
    raise exception 'SINAIS_LEGADO_SEM_VINCULO';
  end if;
  begin
    perform public.confirmar_origem_apontamento_v2(fixture_id(66),fixture_id(64),'Fora do contrato');
    raise exception 'SINAIS_CONTRATO_CRUZADO';
  exception when insufficient_privilege then null;
  end;
  perform set_config('fixture.review_denied','true',true);
  begin
    perform public.confirmar_origem_apontamento_v2(fixture_id(66),fixture_id(63),'Sem permissão de revisão');
    raise exception 'SINAIS_REVISOR_NEGADO';
  exception when insufficient_privilege then null;
  end;
  perform set_config('fixture.review_denied','false',true);
  perform public.confirmar_origem_apontamento_v2(fixture_id(65),fixture_id(62),'Origem confirmada a partir do parecer');
  origem:=public.confirmar_origem_apontamento_v2(fixture_id(66),fixture_id(63),'Origem confirmada a partir do parecer');
  if origem is distinct from public.confirmar_origem_apontamento_v2(
    fixture_id(66),fixture_id(63),'Origem confirmada a partir do parecer'
  ) then
    raise exception 'SINAIS_REPLAY_DUPLICADO';
  end if;
  perform public.confirmar_origem_apontamento_v2(fixture_id(67),fixture_id(63),'Outro problema no mesmo requisito');
  if jsonb_array_length(public.obter_sinais_historicos_apontamento_v2(fixture_id(67))->'sinais') is distinct from 0 then
    raise exception 'SINAIS_MERO_REQUISITO_REPETIDO';
  end if;
  resultado:=public.obter_sinais_historicos_apontamento_v2(fixture_id(66));
  if jsonb_array_length(resultado->'sinais') is distinct from 2
     or not (resultado->'sinais' @> '[{"tipo":"mudanca_entendimento","status":"pendente_revisao"},{"tipo":"reincidencia","status":"pendente_revisao"}]'::jsonb)
     or resultado#>>'{sinais,0,evidencias,decisao_anterior,id_decisao}' is distinct from fixture_id(76)::text
     or resultado#>>'{sinais,0,evidencias,decisao_atual,id_decisao}' is distinct from fixture_id(77)::text then
    raise exception 'SINAIS_MATERIAIS_REINCIDENCIA_E_MUDANCA: %',resultado;
  end if;
  proposta:=public.encaminhar_sinal_historico_v2(fixture_id(66),fixture_id(65),'mudanca_entendimento');
  if public.encaminhar_sinal_historico_v2(fixture_id(66),fixture_id(65),'mudanca_entendimento')
       is distinct from proposta
     or (select count(*) from public.regras_candidatas)<>1
     or not exists (select 1 from public.regras_candidatas where id=proposta
       and status='em_revisao' and efeito_proposto='informativo'
       and fonte#>>'{sinal,evidencias,decisao_anterior,id_decisao}'=fixture_id(76)::text) then
    raise exception 'SINAIS_PROPOSTA_INFORMATIVA_AUDITAVEL';
  end if;
  begin
    perform public.encaminhar_sinal_historico_v2(fixture_id(67),fixture_id(65),'mudanca_entendimento');
    raise exception 'SINAIS_PROPOSTA_SEM_ORIGEM';
  exception when sqlstate 'PT409' then null;
  end;
  update public.itens_pacote_competencia set hash=repeat('3',64) where id_pacote=fixture_id(75);
  resultado:=public.obter_sinais_historicos_apontamento_v2(fixture_id(66));
  if jsonb_array_length(resultado->'sinais') is distinct from 1
     or resultado#>>'{sinais,0,tipo}' is distinct from 'reincidencia' then
    raise exception 'SINAIS_EXIGE_VERSAO_APRESENTADA';
  end if;
  insert into public.tarefas_diligencia values
    (fixture_id(78),fixture_id(1),fixture_id(2),fixture_id(120),fixture_id(20),fixture_id(79),
     'concluida',fixture_id(65),'aprovada');
  if jsonb_array_length(public.obter_sinais_historicos_apontamento_v2(fixture_id(66))->'sinais') is distinct from 0 then
    raise exception 'SINAIS_EXIGE_SOLUCAO_COM_PROVA';
  end if;
  perform set_config('fixture.contract_denied', 'true', true);
  begin
    perform public.obter_sinais_historicos_apontamento_v2(fixture_id(66));
    raise exception 'SINAIS_LEITOR_FORA_DO_ESCOPO';
  exception when insufficient_privilege then null;
  end;
  if has_function_privilege('anon','public.obter_sinais_historicos_apontamento_v2(uuid,integer)','EXECUTE')
     or has_function_privilege('service_role','public.confirmar_origem_apontamento_v2(uuid,uuid,text)','EXECUTE') then
    raise exception 'SINAIS_ACL';
  end if;
end;
$$;
select 'V2_77B_SINAIS_HISTORICOS_PASS';
