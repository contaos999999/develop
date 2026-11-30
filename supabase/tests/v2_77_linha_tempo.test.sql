-- Banco novo, isolado das fixtures de escrita e do ambiente HML.
create schema auth;
create schema privado;
do $$
declare perfil text;
begin
  foreach perfil in array array['anon','authenticated','service_role'] loop
    if not exists(select 1 from pg_roles where rolname=perfil) then
      execute format('create role %I',perfil);
    end if;
  end loop;
end
$$;
create function public.fixture_tempo_id(n integer) returns uuid language sql immutable as $$
  select ('77000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid
$$;
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('fixture.actor',true),'')::uuid
$$;
create function privado.sessao_usuario_ativa() returns boolean language sql stable as $$
  select auth.uid() is not null
$$;
create function privado.usuario_tem_acesso_contrato(id uuid) returns boolean language sql stable as $$
  select id=public.fixture_tempo_id(2)
$$;
create table public.competencias(id uuid primary key,id_organizacao uuid,id_contrato uuid);
create table public.apresentacoes_contratante(id uuid,id_organizacao uuid,id_contrato uuid,id_competencia uuid,
  tipo text,apresentado_em timestamptz,id_pacote uuid,numero_rodada integer);
create table public.ciclos_diligencia(id uuid,id_organizacao uuid,id_contrato uuid,id_competencia uuid,
  recebido_em timestamptz,numero_rodada integer,status text);
create table public.pareceres_contratante(id uuid,id_organizacao uuid,id_contrato uuid,id_competencia uuid,id_ciclo uuid,
  id_apresentacao uuid,recebido_em timestamptz,resultado_geral text,parecer_final_favoravel boolean);
create table public.desfechos_apontamentos(id uuid,id_organizacao uuid,id_contrato uuid,id_competencia uuid,
  id_apontamento uuid,id_contestacao uuid,criado_em timestamptz,tipo_desfecho text);
create table public.contestacoes(id uuid,id_organizacao uuid,id_contrato uuid,id_competencia uuid,
  id_ciclo uuid,id_apontamento uuid,hash text);
create table public.itens_pacote_competencia(id uuid,id_organizacao uuid,id_contrato uuid,
  id_competencia uuid,id_pacote uuid,entidade_tipo text,entidade_id uuid,versao_id uuid,hash text);
grant usage on schema auth,privado to authenticated;
grant select on all tables in schema public to authenticated;
alter table public.competencias enable row level security;
alter table public.pareceres_contratante enable row level security;
create policy competencia_fixture on public.competencias for select to authenticated
 using(id_contrato=public.fixture_tempo_id(2));
create policy parecer_fixture on public.pareceres_contratante for select to authenticated
 using(id<>public.fixture_tempo_id(407));
insert into public.competencias values
  (fixture_tempo_id(120),fixture_tempo_id(1),fixture_tempo_id(2)),
  (fixture_tempo_id(122),fixture_tempo_id(8),fixture_tempo_id(9));
insert into public.apresentacoes_contratante values
  (fixture_tempo_id(401),fixture_tempo_id(1),fixture_tempo_id(2),fixture_tempo_id(120),'reapresentacao','2026-11-29T10:00:00Z',fixture_tempo_id(501),2);
insert into public.ciclos_diligencia values
  (fixture_tempo_id(404),fixture_tempo_id(1),fixture_tempo_id(2),fixture_tempo_id(120),'2026-11-29T10:00:00Z',1,'encerrado');
insert into public.pareceres_contratante values
  (fixture_tempo_id(402),fixture_tempo_id(1),fixture_tempo_id(2),fixture_tempo_id(120),fixture_tempo_id(404),fixture_tempo_id(401),
  '2026-11-29T10:00:00Z','favoravel',true),
  (fixture_tempo_id(407),fixture_tempo_id(1),fixture_tempo_id(2),fixture_tempo_id(120),null,null,
  '2026-11-29T10:00:00Z','oculto-por-rls',false);
insert into public.desfechos_apontamentos values
  (fixture_tempo_id(403),fixture_tempo_id(1),fixture_tempo_id(2),fixture_tempo_id(120),fixture_tempo_id(77),null,'2026-11-29T10:00:00Z','aceita'),
  (fixture_tempo_id(999),fixture_tempo_id(8),fixture_tempo_id(9),fixture_tempo_id(120),fixture_tempo_id(88),null,'2026-11-29T10:00:00Z','indevido');
insert into public.contestacoes values
  (fixture_tempo_id(411),fixture_tempo_id(1),fixture_tempo_id(2),fixture_tempo_id(120),fixture_tempo_id(404),fixture_tempo_id(77),'confirmado'),
  (fixture_tempo_id(412),fixture_tempo_id(1),fixture_tempo_id(2),fixture_tempo_id(120),fixture_tempo_id(404),fixture_tempo_id(77),'ausente');
insert into public.itens_pacote_competencia values
  (fixture_tempo_id(413),fixture_tempo_id(1),fixture_tempo_id(2),fixture_tempo_id(120),fixture_tempo_id(501),'contestacao',fixture_tempo_id(411),fixture_tempo_id(411),'confirmado');

\ir ../migrations/20261130002955_v2_77b_linha_tempo_externa.sql

select set_config('fixture.actor',fixture_tempo_id(8)::text,false);
set role authenticated;
do $$
declare primeira jsonb; segunda jsonb; terceira jsonb; cursor_atual jsonb; itens jsonb;
begin
  primeira:=public.listar_linha_tempo_externa_v2(fixture_tempo_id(120),2);
  cursor_atual:=primeira->'proximo_cursor';
  segunda:=public.listar_linha_tempo_externa_v2(fixture_tempo_id(120),2,(cursor_atual->>'instante')::timestamptz,cursor_atual->>'tipo',(cursor_atual->>'id')::uuid);
  cursor_atual:=segunda->'proximo_cursor';
  terceira:=public.listar_linha_tempo_externa_v2(fixture_tempo_id(120),2,(cursor_atual->>'instante')::timestamptz,cursor_atual->>'tipo',(cursor_atual->>'id')::uuid);
  itens:=(primeira->'itens')||(segunda->'itens')||(terceira->'itens');
  if jsonb_array_length(itens)<>5
     or (select count(distinct item->>'id') from jsonb_array_elements(itens) item)<>5
     or terceira->'proximo_cursor'<>'null'::jsonb then
    raise exception 'Paginação perdeu ou duplicou evento empatado';
  end if;
  if not exists(select 1 from jsonb_array_elements(itens) item
     where item->>'tipo'='contestacao_apresentada' and item->>'id_contestacao'=fixture_tempo_id(411)::text)
     or not exists(select 1 from jsonb_array_elements(itens) item
     where item->>'tipo'='desfecho' and item->>'vinculo_confirmado'='false')
     or not exists(select 1 from jsonb_array_elements(itens) item
     where item->>'tipo'='decisao_externa' and item->>'id_apresentacao'=fixture_tempo_id(401)::text)
     or itens::text like '%oculto-por-rls%' or itens::text like '%indevido%' then
    raise exception 'Linha do tempo perdeu vínculo confirmado, marcou legado ou expôs origem';
  end if;
  begin
    perform public.listar_linha_tempo_externa_v2(fixture_tempo_id(122),2);
    raise exception 'Escopo proibido deveria ser negado';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.listar_linha_tempo_externa_v2(fixture_tempo_id(120),2,now());
    raise exception 'Cursor incompleto deveria ser negado';
  exception when sqlstate 'PT400' then null;
  end;
end
$$;
reset role;
do $$
begin
  if has_function_privilege('anon','public.listar_linha_tempo_externa_v2(uuid,integer,timestamptz,text,uuid)','EXECUTE')
     or has_function_privilege('service_role','public.listar_linha_tempo_externa_v2(uuid,integer,timestamptz,text,uuid)','EXECUTE') then
    raise exception 'Privilégio de execução excede authenticated';
  end if;
end
$$;
select 'V2_77B_LINHA_TEMPO_PASS';
