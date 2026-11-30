begin;

create or replace function privado.registrar_reapresentacao(p_id_ciclo uuid, p_idempotency_key text, p_protocolo text default null::text, p_forma_apresentacao text default null::text, p_id_comprovante_arquivo uuid default null::uuid)
returns uuid
language plpgsql
security definer
set search_path=''
as $$
declare v public.ciclos_diligencia%rowtype; v_comp public.competencias%rowtype; v_num int; v_hash text; v_pack_reap uuid; v_pack_comp uuid; v_apres uuid; v_exist public.apresentacoes_contratante%rowtype; v_hash_atual text; v_hash_aprovado text; v_hash_exec text;
 v_itens jsonb; v_hash_manifesto text; v_escopo_valido boolean;
begin
 if auth.uid() is null or not privado.sessao_usuario_ativa() then
   raise exception using errcode='42501',message='Sua sessão não está ativa.';
 end if;
 if p_idempotency_key is null or length(btrim(p_idempotency_key)) not between 1 and 200 then
   raise exception using errcode='PT400',message='Informe uma chave de reapresentação válida.';
 end if;
 select * into v from public.ciclos_diligencia where id=p_id_ciclo for update;
 if v.id is null then raise exception 'Ciclo não encontrado.'; end if;
 select * into v_comp from public.competencias where id=v.id_competencia for update;
 if v_comp.id is null or (v_comp.id_organizacao,v_comp.id_contrato) is distinct from (v.id_organizacao,v.id_contrato)
    or not privado.usuario_tem_acesso_contrato(v.id_contrato)
    or not privado.usuario_possui_perfil(v.id_organizacao,array['administrador','gestor_contrato','prestacao_contas','direcao_aprovador']::text[]) then
   raise exception using errcode='42501',message='Você não possui acesso à reapresentação desta rodada.';
 end if;

 -- A chave já é única na organização. Serialize sua resolução mesmo entre ciclos.
 perform pg_catalog.pg_advisory_xact_lock(
   pg_catalog.hashtextextended(v.id_organizacao::text || ':reapresentacao:' || p_idempotency_key,0)
 );
 select * into v_exist from public.apresentacoes_contratante
   where id_organizacao=v.id_organizacao and idempotency_key=p_idempotency_key;
 if found then
   if (v_exist.id_contrato,v_exist.id_competencia,v_exist.numero_rodada,
       v_exist.tipo,v_exist.apresentado_por,v_exist.protocolo,v_exist.forma_apresentacao,v_exist.id_comprovante_arquivo)
      is distinct from (v.id_contrato,v.id_competencia,v.numero_rodada+1,
       'reapresentacao'::text,auth.uid(),p_protocolo,p_forma_apresentacao,p_id_comprovante_arquivo)
      or not exists (
        select 1 from public.eventos_auditoria e
        where e.id_organizacao=v.id_organizacao and e.evento='ReapresentacaoRegistrada'
          and e.entidade='apresentacoes_contratante' and e.id_entidade=v_exist.id
          and e.depois->>'id_ciclo'=v.id::text
      ) then
     raise exception using errcode='PT409',message='A chave informada pertence a outra intenção de reapresentação.';
   end if;
   return v_exist.id;
 end if;
 if v.status<>'pronto_reapresentar' or v_comp.situacao<>'pode_reapresentar_contratante'
    or coalesce((public.avaliar_portao_reapresentacao(v.id)->>'liberado')::boolean,false) is not true then
   raise exception using errcode='PT409',message='A reapresentação desta rodada não está liberada.';
 end if;
 if p_id_comprovante_arquivo is not null then
   perform 1 from public.arquivos a
   where a.id=p_id_comprovante_arquivo and a.id_organizacao=v.id_organizacao
     and a.id_contrato=v.id_contrato and a.status_seguranca='aprovado'
   for share of a;
   if not found then
     raise exception using errcode='42501',message='O comprovante não está autorizado para este contrato.';
   end if;
 end if;
 v_hash_atual:=privado.hash_contexto_competencia(v.id_competencia);
 select a.hash_contexto into v_hash_aprovado from public.aprovacoes a where a.id_competencia=v.id_competencia and a.tipo='reapresentacao' and a.status='aprovada' order by a.criado_em desc limit 1;
 select e.hash_entrada into v_hash_exec from public.execucoes_analise e where e.id_competencia=v.id_competencia and e.status='concluida' and e.tipo in ('completa','reanálise') order by e.concluida_em desc nulls last,e.criado_em desc limit 1;
 if v_hash_aprovado is distinct from v_hash_atual or v_hash_exec is distinct from v_hash_atual then raise exception 'Os documentos ou dados mudaram após a liberação. Execute nova reanálise e nova aprovação antes de reapresentar.'; end if;
 select coalesce(max(numero),0)+1 into v_num from public.pacotes_reapresentacao where id_ciclo=v.id;
 -- Uma leitura congela tanto os itens quanto a entrada do hash legado.
 with itens as (
   select 'contestacao'::text as tipo, c.id as entidade_id, c.id as versao_id,
     c.hash, jsonb_build_object('id_apontamento',c.id_apontamento,'numero_versao',c.versao) as metadados,
     (c.id_organizacao,c.id_contrato,c.id_competencia) =
       (v.id_organizacao,v.id_contrato,v.id_competencia)
       and a.id is not null and c.aprovado_por is not null and c.aprovado_em is not null as valido
   from public.contestacoes c
   left join public.apontamentos_contratante a on a.id=c.id_apontamento
     and (a.id_organizacao,a.id_contrato,a.id_competencia,a.id_ciclo) =
         (v.id_organizacao,v.id_contrato,v.id_competencia,v.id)
   where c.id_ciclo=v.id and c.status_aprovacao='aprovada'
   union all
   select 'tarefa_evidencia',t.id,vd.id,vd.hash,'{}'::jsonb,
     (t.id_organizacao,t.id_contrato,t.id_competencia) =
       (v.id_organizacao,v.id_contrato,v.id_competencia)
     and (vd.id_organizacao,vd.id_contrato)=(v.id_organizacao,v.id_contrato)
     and (vd.id_documento_contrato is not null or dc.id is not null)
   from public.tarefas_diligencia t
   join public.versoes_documento vd on vd.id=t.id_evidencia_versao_documento
   left join public.documentos_competencia dc on dc.id=vd.id_documento_competencia
     and (dc.id_organizacao,dc.id_contrato,dc.id_competencia) =
         (v.id_organizacao,v.id_contrato,v.id_competencia)
   where t.id_ciclo=v.id and t.status='concluida'
 )
 select encode(extensions.digest(string_agg(coalesce(hash,''),'|' order by coalesce(hash,'')),'sha256'),'hex'),
   coalesce(jsonb_agg(jsonb_build_object('tipo',tipo,'entidade_id',entidade_id,
     'versao_id',versao_id,'hash',hash,'metadados',metadados)
     order by tipo,entidade_id,versao_id),'[]'::jsonb),
   coalesce(bool_and(coalesce(valido,false) and nullif(btrim(hash),'') is not null),true)
 into v_hash,v_itens,v_escopo_valido from itens;
 if not v_escopo_valido then
   raise exception using errcode='PT409',message='O pacote contém uma origem sem vínculo ou aprovação verificável nesta rodada.';
 end if;
 v_hash_manifesto:=encode(extensions.digest(v_itens::text,'sha256'),'hex');
 v_hash:=coalesce(v_hash,encode(extensions.digest(v.id::text,'sha256'),'hex'));
 insert into public.pacotes_reapresentacao(id_organizacao,id_contrato,id_competencia,id_ciclo,numero,hash,snapshot,criado_por)
 values(v.id_organizacao,v.id_contrato,v.id_competencia,v.id,v_num,v_hash,jsonb_build_object('rodada',v.numero_rodada,'portao',public.avaliar_portao_reapresentacao(v.id),'hash_contexto',v_hash_atual,
   'manifesto_versao',1,'hash_manifesto',v_hash_manifesto,'itens_manifesto',jsonb_array_length(v_itens)),
   auth.uid()) returning id into v_pack_reap;
 insert into public.pacotes_competencia(id_organizacao,id_contrato,id_competencia,numero,tipo,status,hash_pacote,criado_por,congelado_em)
 values(v.id_organizacao,v.id_contrato,v.id_competencia,v_num,'reapresentacao','apresentado',v_hash,auth.uid(),now()) returning id into v_pack_comp;
 insert into public.itens_pacote_competencia(id_organizacao,id_contrato,id_competencia,id_pacote,
   entidade_tipo,entidade_id,versao_id,hash,ordem,metadados)
 select v.id_organizacao,v.id_contrato,v.id_competencia,v_pack_comp,item->>'tipo',
   (item->>'entidade_id')::uuid,(item->>'versao_id')::uuid,item->>'hash',ordem,item->'metadados'
 from jsonb_array_elements(v_itens) with ordinality as manifesto(item,ordem);
 insert into public.apresentacoes_contratante(id_organizacao,id_contrato,id_competencia,id_pacote,numero_rodada,tipo,protocolo,forma_apresentacao,id_comprovante_arquivo,idempotency_key,apresentado_por)
 values(v.id_organizacao,v.id_contrato,v.id_competencia,v_pack_comp,v.numero_rodada+1,'reapresentacao',p_protocolo,p_forma_apresentacao,p_id_comprovante_arquivo,p_idempotency_key,auth.uid()) returning id into v_apres;
 update public.pacotes_reapresentacao set reapresentado_em=now() where id=v_pack_reap;
 update public.ciclos_diligencia set status='reapresentado' where id=v.id;
 update public.competencias set situacao='reapresentado' where id=v.id_competencia;
 perform privado.registrar_evento_auditoria(v.id_organizacao,'ReapresentacaoRegistrada','apresentacoes_contratante',v_apres,null,jsonb_build_object('id_ciclo',v.id,'id_pacote_reapresentacao',v_pack_reap,'id_pacote_competencia',v_pack_comp,'hash_contexto',v_hash_atual,
   'manifesto_versao',1,'hash_manifesto',v_hash_manifesto));
 return v_apres;
end;
$$;

commit;
