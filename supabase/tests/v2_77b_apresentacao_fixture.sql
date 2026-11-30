alter table public.competencias add column versao_pacote_atual integer;
alter table public.aprovacoes
  add column id uuid default gen_random_uuid(),
  add column id_organizacao uuid,
  add column id_contrato uuid;
alter table public.execucoes_analise
  add column id uuid default gen_random_uuid(),
  add column id_organizacao uuid,
  add column id_contrato uuid;
alter table public.documentos_competencia add column tipo text, add column situacao text;
alter table public.versoes_documento add column numero_versao integer;
create table public.pareceres_internos (
  id uuid primary key,id_organizacao uuid,id_contrato uuid,id_competencia uuid,
  versao integer,hash text,status text,aprovado_por uuid,aprovado_em timestamptz
);
create function privado.exigir_permissao_rbac(uuid,text,text,uuid)
returns void language plpgsql as $$
begin
  if not privado.usuario_tem_acesso_contrato($4) or $2<>'apresentacoes' or $3<>'apresentar'
     or coalesce(current_setting('fixture.rbac_denied',true),'')='true' then
    raise exception using errcode='42501',message='Negado pela matriz da fixture';
  end if;
end;
$$;
create function privado.snapshot_contexto_competencia(uuid) returns jsonb
language sql stable as $$
  select jsonb_build_object('documentos',coalesce((
    select jsonb_agg(jsonb_build_object('documento',to_jsonb(d),'versao',to_jsonb(v)) order by d.id)
    from public.documentos_competencia d join lateral (
      select * from public.versoes_documento x where x.id_documento_competencia=d.id
      order by numero_versao desc limit 1
    ) v on true where d.id_competencia=$1 and d.situacao='ativo'
  ),'[]'::jsonb));
$$;
create or replace function privado.hash_contexto_competencia(uuid) returns text
language sql stable as $$
  select encode(extensions.digest(privado.snapshot_contexto_competencia($1)::text,'sha256'),'hex');
$$;

create function public.fixture_apresentacao(base integer) returns void language plpgsql as $$
declare
  c uuid:=fixture_id(base);
  org uuid:=fixture_id(1);
  ct uuid:=fixture_id(2);
  hash_contexto text;
begin
  insert into public.competencias values (c,org,ct,'pode_apresentar_contratante',0);
  insert into public.documentos_competencia
    values(fixture_id(base+1),org,ct,c,'comprovante','ativo');
  insert into public.versoes_documento
    values(fixture_id(base+2),repeat('a',64),org,ct,null,fixture_id(base+1),1),
          (fixture_id(base+3),repeat('b',64),org,ct,null,fixture_id(base+1),2);
  insert into public.pareceres_internos
    values(fixture_id(base+4),org,ct,c,1,repeat('c',64),'substituido',fixture_id(5),now()),
          (fixture_id(base+5),org,ct,c,2,repeat('d',64),'aprovado',fixture_id(5),now());
  hash_contexto:=privado.hash_contexto_competencia(c);
  insert into public.aprovacoes(id,id_organizacao,id_contrato,id_competencia,tipo,status,hash_contexto,criado_em)
    values(fixture_id(base+6),org,ct,c,'apresentacao','aprovada',hash_contexto,now());
  insert into public.execucoes_analise(id,id_organizacao,id_contrato,id_competencia,status,tipo,hash_entrada,concluida_em,criado_em)
    values(fixture_id(base+7),org,ct,c,'concluida','completa',hash_contexto,now(),now());
end;
$$;
select fixture_apresentacao(n) from unnest(array[201,221,241,261,281]) n;
