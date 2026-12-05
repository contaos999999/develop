-- Teste do PostgreSQL restaurado localmente, com registros sintéticos e rollback.
begin;

insert into auth.users(id,aud,role,email,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
values
('50300000-0000-4000-8000-000000000001','authenticated','authenticated','financeiro.v350@contaos.invalid','{}','{"nome":"Financeiro V350"}',now(),now()),
('50300000-0000-4000-8000-000000000002','authenticated','authenticated','leitor.v350@contaos.invalid','{}','{"nome":"Leitor V350"}',now(),now());
insert into auth.sessions(id,user_id,created_at,updated_at,aal,not_after)
values
('50300000-0000-4000-8000-000000000003','50300000-0000-4000-8000-000000000001',now(),now(),'aal1',now()+interval '1 hour'),
('50300000-0000-4000-8000-000000000004','50300000-0000-4000-8000-000000000002',now(),now(),'aal1',now()+interval '1 hour');

insert into public.organizacoes(id,razao_social,nome_fantasia)
values ('50300000-0000-4000-8000-000000000011','Organização financeira A','Financeira A'),
       ('50300000-0000-4000-8000-000000000012','Organização financeira B','Financeira B');
insert into public.vinculos_usuarios(id_organizacao,id_usuario,perfil,escopo_todos_contratos)
values ('50300000-0000-4000-8000-000000000011','50300000-0000-4000-8000-000000000001','financeiro',true),
       ('50300000-0000-4000-8000-000000000011','50300000-0000-4000-8000-000000000002','leitor',true);

insert into public.contratantes(id,id_organizacao,razao_social)
values ('50300000-0000-4000-8000-000000000021','50300000-0000-4000-8000-000000000011','Contratante V350-A'),
       ('50300000-0000-4000-8000-000000000022','50300000-0000-4000-8000-000000000012','Contratante V350-B');
insert into public.contratos(id,id_organizacao,id_contratante,numero,objeto,inicio,situacao)
values
('50300000-0000-4000-8000-000000000031','50300000-0000-4000-8000-000000000011','50300000-0000-4000-8000-000000000021','V350-A','Escopo A','2026-01-01','ativo'),
('50300000-0000-4000-8000-000000000032','50300000-0000-4000-8000-000000000012','50300000-0000-4000-8000-000000000022','V350-B','Escopo B','2026-01-01','ativo'),
('50300000-0000-4000-8000-000000000033','50300000-0000-4000-8000-000000000011','50300000-0000-4000-8000-000000000021','V350-C','Sem registros','2026-01-01','ativo');

insert into public.transacoes_financeiras(id_organizacao,id_contrato,data,descricao,valor,tipo,hash_origem,status_fluxo)
values
('50300000-0000-4000-8000-000000000011','50300000-0000-4000-8000-000000000031','2026-05-01','Valor sintético exato',9999999999999999.98,'entrada',repeat('a',64),'registrada'),
('50300000-0000-4000-8000-000000000011','50300000-0000-4000-8000-000000000031','2026-05-31','Um centavo',0.01,'entrada',repeat('b',64),'paga'),
('50300000-0000-4000-8000-000000000011','50300000-0000-4000-8000-000000000031','2026-05-14','Registro cancelado',80,'entrada',repeat('c',64),'cancelada'),
('50300000-0000-4000-8000-000000000011','50300000-0000-4000-8000-000000000031','2026-04-30','Fora do período',50,'entrada',repeat('d',64),'registrada'),
('50300000-0000-4000-8000-000000000012','50300000-0000-4000-8000-000000000032','2026-05-14','Escopo estrangeiro',90,'entrada',repeat('e',64),'registrada');
insert into public.conciliacoes(id_organizacao,id_contrato,periodo,tipo,status,saldo_origem,saldo_contaos,diferenca) values
('50300000-0000-4000-8000-000000000011','50300000-0000-4000-8000-000000000031','2026-05-01','bancaria','com_diferenca',1.01,1.00,0.01);
insert into public.fontes_financeiras(id,id_organizacao,id_contrato,tipo,nome) values
('50300000-0000-4000-8000-000000000040','50300000-0000-4000-8000-000000000011','50300000-0000-4000-8000-000000000031','extrato','Fonte sintética');
insert into public.importacoes_financeiras(id_organizacao,id_contrato,id_fonte,hash,chave_deduplicacao,status,total_importado,total_rejeitado) values
('50300000-0000-4000-8000-000000000011','50300000-0000-4000-8000-000000000031','50300000-0000-4000-8000-000000000040',repeat('f',64),'v350-exemplo','processando',0,0);

set local role authenticated;
select set_config('request.jwt.claim.sub','50300000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"50300000-0000-4000-8000-000000000001","role":"authenticated","session_id":"50300000-0000-4000-8000-000000000003","aal":"aal1"}',true);

do $$
declare
  painel jsonb;
  contrato_a constant uuid:='50300000-0000-4000-8000-000000000031';
  contrato_b constant uuid:='50300000-0000-4000-8000-000000000032';
  contrato_vazio constant uuid:='50300000-0000-4000-8000-000000000033';
begin
  painel:=public.obter_dashboard_financeiro_v3(contrato_a,'2026-05-01','2026-05-31');
  if painel->>'quantidade_movimentos' is distinct from '3'
     or painel#>>'{totais_por_tipo,0,total_registrado}' is distinct from '9999999999999999.99'
     or painel#>>'{totais_por_tipo,0,quantidade}' is distinct from '2'
     or jsonb_typeof(painel#>'{ultimos_movimentos,0,valor}') is distinct from 'string'
     or painel#>>'{ultimos_movimentos,0,status_fluxo}' is distinct from 'paga'
     or painel#>>'{conciliacoes,0,diferenca}' is distinct from '0.01'
     or painel#>>'{importacoes_recentes,0,status}' is distinct from 'processando' then
    raise exception 'V350_DASHBOARD_PRECISAO_E_ESTADOS';
  end if;
  painel:=public.obter_dashboard_financeiro_v3(contrato_vazio,'2026-05-01','2026-05-31');
  if painel->>'quantidade_movimentos' is distinct from '0'
     or painel->'ultimos_movimentos' is distinct from '[]'::jsonb then
    raise exception 'V350_DASHBOARD_VAZIO';
  end if;
  begin
    perform public.obter_dashboard_financeiro_v3(contrato_b,'2026-05-01','2026-05-31');
    raise exception 'V350_OUTRA_ORGANIZACAO';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.obter_dashboard_financeiro_v3(contrato_a,'2020-01-01','2026-05-01');
    raise exception 'V350_DASHBOARD_PERIODO_INVALIDO';
  exception when sqlstate 'PT400' then null;
  end;
  perform set_config('request.jwt.claim.sub','50300000-0000-4000-8000-000000000002',true);
  perform set_config('request.jwt.claims','{"sub":"50300000-0000-4000-8000-000000000002","role":"authenticated","session_id":"50300000-0000-4000-8000-000000000004","aal":"aal1"}',true);
  begin
    perform public.obter_dashboard_financeiro_v3(contrato_a,'2026-05-01','2026-05-31');
    raise exception 'V350_DASHBOARD_PERFIL_NEGADO';
  exception when insufficient_privilege then null;
  end;
end;
$$;
reset role;
select 'V350_DASHBOARD_FINANCEIRO_PASS';
rollback;
