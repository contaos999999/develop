"""Provision isolated HML users and exercise regular 77B through live Auth and RPCs."""

import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import Request, urlopen
from uuid import UUID, uuid4

REF = "gklhhhyosgasnyoxlrui"
ORIGIN = f"https://{REF}.supabase.co"
PUBLIC_KEY = "sb_publishable_sHKZ-UiYCbkEFMqR1QbHMA_iCSLL8Am"
SCOPE = "CONTAOS-HML-77B"


class FixtureError(Exception):
    pass


def require(condition, code):
    if not condition:
        raise FixtureError(code)


def sql(database, statement):
    process = subprocess.run(
        ["psql", database, "-X", "-qAt", "-v", "ON_ERROR_STOP=1"],
        input=statement, text=True, capture_output=True, timeout=45,
    )
    require(process.returncode == 0, "HML_SQL_FAILED")
    return process.stdout.strip()


def quote(value):
    return "'" + str(value).replace("'", "''") + "'"


def request(method, path, key, payload=None, token=None):
    headers = {"apikey": key, "Content-Type": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    try:
        with urlopen(Request(
            ORIGIN + path,
            data=json.dumps(payload).encode() if payload is not None else None,
            headers=headers, method=method,
        ), timeout=25) as response:
            raw = response.read()
            return response.status, json.loads(raw) if raw else None
    except HTTPError as error:
        return error.code, None
    except (OSError, URLError, ValueError):
        return 0, None


def fixture(actor, index, run):
    marker = str(uuid4())
    return {
        "actor": actor,
        "org": str(uuid4()), "contractor": str(uuid4()), "contract": str(uuid4()),
        "competence": str(uuid4()), "review": str(uuid4()), "analysis": str(uuid4()),
        "label": f"ContaOS HML 77B {run} {actor}", "membership": str(uuid4()),
        "email": f"contaos-hml-77b-{marker}@example.invalid",
        "password": secrets.token_urlsafe(36) + "Aa1!",
        "marker": marker,
        "period": f"2026-{index + 8:02d}",
    }


def write(path, value):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as file:
        file.write(json.dumps(value, indent=2) + "\n")


def persist(database, fixtures):
    commands = ["begin;"]
    for fields in fixtures:
        q = {k: quote(v) for k, v in fields.items() if k not in {"email", "password"}}
        month = quote(fields["period"] + "-01")
        commands.extend([
            f"insert into public.organizacoes(id,razao_social,nome_fantasia) values({q['org']},{q['label']},{q['label']});",
            f"insert into public.contratantes(id,id_organizacao,razao_social) values({q['contractor']},{q['org']},{q['label']});",
            f"insert into public.contratos(id,id_organizacao,id_contratante,numero,objeto,inicio) values({q['contract']},{q['org']},{q['contractor']},{q['label']},'Fixture HML 77B',{month});",
            f"insert into public.vinculos_usuarios(id,id_organizacao,id_usuario,perfil,escopo_todos_contratos,fim_em) values({q['membership']},{q['org']},{q['id']},'prestacao_contas',false,now()+interval '2 hours');",
            f"insert into public.vinculos_usuario_contratos(id_organizacao,id_vinculo_usuario,id_contrato) values({q['org']},{q['membership']},{q['contract']});",
            f"insert into public.competencias(id,id_organizacao,id_contrato,competencia_referencia,periodo_inicio,periodo_fim,situacao) values({q['competence']},{q['org']},{q['contract']},{month},{month},({month}::date + interval '1 month - 1 day')::date,'pode_apresentar_contratante');",
            f"insert into public.pareceres_internos(id,id_organizacao,id_contrato,id_competencia,versao,texto,hash,status,autor,aprovado_por,aprovado_em) values({q['review']},{q['org']},{q['contract']},{q['competence']},1,'Parecer sintético de homologação',{quote(hashlib.sha256(fields['review'].encode()).hexdigest())},'aprovado',{q['id']},{q['id']},now());",
            f"""insert into public.execucoes_analise(id,id_organizacao,id_contrato,id_competencia,tipo,status,hash_entrada,concluida_em)
                select {q['analysis']},{q['org']},{q['contract']},{q['competence']},'completa','concluida',
                  encode(extensions.digest(privado.snapshot_contexto_competencia({q['competence']})::text,'sha256'),'hex'),now();""",
            f"""insert into public.aprovacoes(id_organizacao,id_contrato,id_competencia,tipo,status,aprovado_por,hash_contexto,id_execucao_analise)
                select {q['org']},{q['contract']},{q['competence']},'apresentacao','aprovada',{q['id']},hash_entrada,id
                from public.execucoes_analise where id={q['analysis']};""",
        ])
    commands.append("commit;")
    sql(database, "\n".join(commands))


def login(actor):
    status, data = request("POST", "/auth/v1/token?grant_type=password", PUBLIC_KEY, {
        "email": actor["email"], "password": actor["password"],
    })
    require(status == 200 and isinstance(data, dict), "HML_AUTH_LOGIN")
    token = data.get("access_token")
    require(bool(token), "HML_AUTH_SESSION")
    status, user = request("GET", "/auth/v1/user", PUBLIC_KEY, token=token)
    require(status == 200 and isinstance(user, dict) and user.get("id") == actor["id"]
            and (user.get("app_metadata") or {}).get("fixture_request_id") == actor["marker"]
            and (user.get("app_metadata") or {}).get("synthetic") is True, "HML_AUTH_ATTESTATION")
    return token


def timeline(competence, token):
    return request("POST", "/rest/v1/rpc/listar_linha_tempo_externa_v2", PUBLIC_KEY,
                   {"p_id_competencia": competence}, token)


def exercise(actor, other, token):
    status, empty = timeline(actor["competence"], token)
    require(status == 200 and empty["id_organizacao"] == actor["org"] and empty["itens"] == [],
            "HML_TIMELINE_OWN_EMPTY")
    status, _ = timeline(other["competence"], token)
    require(status == 403, "HML_TIMELINE_CROSS_DENIAL")
    body = {
        "p_id_competencia": actor["competence"],
        "p_idempotency_key": actor["marker"], "p_protocolo": "HML-77B",
    }
    rpc = "/rest/v1/rpc/registrar_apresentacao"
    status, presentation = request("POST", rpc, PUBLIC_KEY, body, token)
    require(status == 200 and isinstance(presentation, str) and bool(UUID(presentation)), "HML_PRESENTATION_CREATE")
    status, replay = request("POST", rpc, PUBLIC_KEY, body, token)
    require(status == 200 and replay == presentation, "HML_PRESENTATION_REPLAY")
    status, result = timeline(actor["competence"], token)
    require(status == 200 and result["id_contrato"] == actor["contract"]
            and len(result["itens"]) == 1 and result["itens"][0]["id_apresentacao"] == presentation
            and result["itens"][0]["tipo"] == "apresentacao", "HML_TIMELINE_PRESENTATION")
    return presentation


def quarantine(database, admin, actors):
    ids = []
    for row in actors:
        if not row.get("id"):
            identity = sql(database, f"""select id from auth.users where email={quote(row['email'])}
                and raw_app_meta_data->>'fixture_request_id'={quote(row['marker'])}
                and raw_app_meta_data->>'scope'={quote(SCOPE)};""")
            if not identity:
                continue
            row["id"] = str(UUID(identity))
        ids.append(quote(row["id"]))
    if ids:
        orgs = ",".join(quote(row["org"]) for row in actors)
        memberships = ",".join(quote(row["membership"]) for row in actors)
        sql(database, f"""begin;
            update public.vinculos_usuario_contratos set ativo=false,revogado_em=now()
              where id_organizacao in ({orgs}) and id_vinculo_usuario in ({memberships});
            update public.vinculos_usuarios set ativo=false where id_usuario in ({','.join(ids)})
              and id in ({memberships}) and id_organizacao in ({orgs});
            commit;""")
    if actors:
        sql(database, f"update public.organizacoes set situacao='inativa' where id in ({','.join(quote(x['org']) for x in actors)}) and nome_fantasia like 'ContaOS HML 77B %';")
    status_ok = True
    for row in actors:
        if row.get("id"):
            status, _ = request("PUT", "/auth/v1/admin/users/" + row["id"], admin,
                                {"ban_duration": "876000h"}, token=admin)
            status_ok = status == 200 and status_ok
    require(status_ok, "HML_AUTH_QUARANTINE")
    if ids:
        require(sql(database, f"select not exists(select 1 from public.vinculos_usuarios where id_usuario in ({','.join(ids)}) and ativo);") == "t",
                "HML_LINK_QUARANTINE")


def main():
    database = os.environ.get("DATABASE_URL", "")
    admin = os.environ.get("AUTH_ADMIN_KEY", "")
    db_url = urlsplit(database)
    root = Path(os.environ["RUNNER_TEMP"]).resolve()
    frontend = os.environ.get("FRONTEND_SHA", "")
    tested = os.environ.get("GITHUB_SHA", "")
    run = os.environ.get("GITHUB_RUN_ID", "")
    attempt = os.environ.get("GITHUB_RUN_ATTEMPT", "")
    require(db_url.scheme in {"postgres", "postgresql"} and
            db_url.username == f"postgres.{REF}" and
            (db_url.hostname or "").endswith(".pooler.supabase.com") and bool(admin), "HML_CONFIGURATION")
    require(os.environ.get("GITHUB_REPOSITORY") == "contaos999999/develop" and
            os.environ.get("GITHUB_REF") == "refs/heads/main" and
            os.environ.get("GITHUB_EVENT_NAME") == "workflow_dispatch" and
            all(re.fullmatch("[0-9a-f]{40}", value) for value in (frontend, tested)) and
            run.isascii() and run.isdigit() and attempt.isascii() and attempt.isdigit(), "HML_PROVENANCE")
    require(sql(database, "select count(*) from supabase_migrations.schema_migrations where version in ('20261130002955','20261130005639','20261130010839');") == "3", "HML_MIGRATIONS")
    directory = root / "contaos-77b-hml"
    directory.mkdir(mode=0o700, exist_ok=False)
    private = directory / "fixtures.json"
    report = {
        "status": "FAIL", "run_id": run, "attempt": attempt,
        "frontend_sha": frontend, "backend_sha": tested, "casos": [],
    }
    actors = []
    try:
        for index, label in enumerate(("A", "B")):
            actor = fixture(label, index, f"{run}-{attempt}")
            actors.append(actor)
            status, body = request("POST", "/auth/v1/admin/users", admin, {
                "email": actor["email"], "password": actor["password"], "email_confirm": True,
                "app_metadata": {"synthetic": True, "scope": SCOPE, "fixture_request_id": actor["marker"]},
            }, token=admin)
            require(status in {200, 201} and isinstance(body, dict) and bool(body.get("id")), "HML_AUTH_CREATION")
            actor["id"] = str(UUID(body["id"]))
        persist(database, actors)
        for actor, other in (actors, actors[::-1]):
            token = login(actor)
            try:
                actor["presentation"] = exercise(actor, other, token)
                report["casos"].append({"ator": actor["actor"], "auth_timeline_presentation_rls": "PASS"})
            finally:
                request("POST", "/auth/v1/logout?scope=local", PUBLIC_KEY, token=token)
        write(private, [{k: actor[k] for k in ("email", "password", "label", "competence", "presentation")} for actor in actors])
        clean_env = {k: os.environ[k] for k in ("PATH", "HOME", "RUNNER_TEMP", "CONTAOS_PLAYWRIGHT_MODULE") if k in os.environ}
        result = subprocess.run(["node", "supabase/tests/v2_77b_live_browser.mjs", str(private)],
                                env=clean_env, capture_output=True, timeout=160)
        if result.returncode != 0:
            detail = re.fullmatch(rb"V2_77B_BROWSER_FAILED (SETUP|AUTH|ORG|TIMELINE|ORIGIN|BACK|ISOLATION)\s*", result.stderr)
            if detail:
                report["browser_stage"] = detail.group(1).decode()
        require(result.returncode == 0 and result.stdout.strip() == b"V2_77B_BROWSER_PRESENTATION_RLS_PASS",
                "HML_BROWSER_JOURNEY")
        report["status"] = "PASS"
        report["browser"] = "APRESENTACAO_E_ISOLAMENTO"
    except FixtureError as error:
        report["error"] = str(error)
    except Exception:
        report["error"] = "HML_EXECUTION_FAILED"
    finally:
        private.unlink(missing_ok=True)
        try:
            quarantine(database, admin, actors)
            report["quarentena"] = "PASS"
        except Exception:
            report["quarentena"] = "FAIL"
            report["status"] = "FAIL"
        write(directory / "report.json", report)
    print(json.dumps(report, ensure_ascii=False))
    return 0 if report["status"] == "PASS" else 1


def self_test():
    from unittest.mock import patch

    actor, other = [fixture(label, index, "unit") for index, label in enumerate(("A", "B"))]
    for item in (actor, other):
        item["id"] = str(uuid4())
    presentation = str(uuid4())
    own = {"id_organizacao": actor["org"], "id_contrato": actor["contract"], "itens": []}
    event = {"id_apresentacao": presentation, "tipo": "apresentacao"}
    outcomes = [(200, own), (403, None), (200, presentation), (200, presentation),
                (200, {**own, "itens": [event]})]
    with patch(__name__ + ".request", side_effect=outcomes) as transport:
        assert exercise(actor, other, "test-token") == presentation
        assert transport.call_args_list[1].args[3]["p_id_competencia"] == other["competence"]
        assert transport.call_args_list[2].args[3] == transport.call_args_list[3].args[3]
    with patch(__name__ + ".request", side_effect=[outcomes[0], (200, own)]) as transport:
        try:
            exercise(actor, other, "test-token")
            raise AssertionError("cross-organization timeline accepted")
        except FixtureError as error:
            assert str(error) == "HML_TIMELINE_CROSS_DENIAL"
        assert transport.call_count == 2
    with patch(__name__ + ".sql") as database:
        persist("test-db", [actor, other])
        query = database.call_args.args[1]
        assert query.count("'prestacao_contas',false") == 2
        assert query.count("insert into public.vinculos_usuario_contratos") == 2
        assert "administradores_master" not in query
        assert "auth.users" not in query
        assert "insert into public.apresentacoes_contratante" not in query
    print("V2_77B_HML_SELF_TEST_PASS")


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["--self-test"]:
            self_test()
            raise SystemExit(0)
        require(not sys.argv[1:], "HML_ARGUMENT")
        raise SystemExit(main())
    except FixtureError as error:
        print("V2_77B_HML_BLOCKED " + str(error))
        raise SystemExit(1)
    except Exception:
        print("V2_77B_HML_BLOCKED HML_PREPARATION_FAILED")
        raise SystemExit(1)
