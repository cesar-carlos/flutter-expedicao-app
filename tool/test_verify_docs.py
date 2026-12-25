"""Exercita o verificador em memória e as rotas críticas dos índices publicados."""

import unittest

from doc_contracts import dart_contracts
from doc_policy import check_context

from verify_docs import (
    ALIAS, HOME, LINK, PICKING, RULE_INDEX, RULES, SOCKET, anchors,
    markdown_lines, repository_files, route_errors, validate,
)


class IndexTests(unittest.TestCase):
    def setUp(self):
        table = "| Ajuste | [Guia](#ação) | [Código](../lib/a.dart) | [Teste](../test/a_test.dart) |"
        self.files = {
            RULE_INDEX: "---\ndescription: Índice\n---\nConsulte `geral.mdc`.",
            ".cursor/rules/geral.mdc": "---\ndescription: Geral\n---\n# Geral\nInstruções.",
            HOME: "# Ação\n[Área](separacao/README.md) [Canais](socket.md)\n" + table.replace("Ajuste", "Botão"),
            PICKING: "# Ação\n" + table.replace("Ajuste", "Fila").replace("../", "../../"),
            SOCKET: "| [Fila](integracao/fila.md) | `separacao.fila` |",
            "docs/integracao/fila.md": "# Fila\n`separacao.fila`",
            "lib/a.dart": "const channel = 'separacao.fila';",
            "test/a_test.dart": "",
        }

    def expect_failure(self, reason):
        self.assertIn(reason, "\n".join(validate(self.files)))

    def test_correct_index_accepts_unicode_aliases_and_ignores_examples(self):
        self.files[HOME] += (
            '\n<a id="antigo"></a>\n[Anterior](#antigo) [Ação](#a%C3%A7%C3%A3o)'
            '\n~~~\n[Exemplo](inexistente.md)\n~~~\n[Externo](https://example.org)'
        )
        self.assertEqual(validate(self.files), [])

    def test_invalid_anchors_and_file_case(self):
        self.files[HOME] += "\n[A](#ausente) [B](Socket.md)"
        self.expect_failure("âncora inexistente #ausente")
        self.expect_failure("destino inexistente Socket.md")

    def test_empty_test_directory_and_missing_flutter_target(self):
        self.files[HOME] += "\n[Suíte](../test/helpers/)\n~~~\nflutter test test/ausente\n~~~"
        self.files["test/helpers/mock.dart"] = ""
        self.expect_failure("pasta sem testes")
        self.expect_failure("teste inexistente test/ausente")

    def test_missing_test_and_incorrect_columns(self):
        self.files[HOME] = self.files[HOME].replace("../test/a_test.dart", "../lib/a.dart")
        self.files[PICKING] = self.files[PICKING].replace("[Código](../../lib/a.dart)", "")
        self.expect_failure("teste focado inválido")
        self.expect_failure("informe guia, código e teste focado")

    def test_rule_or_guide_without_index(self):
        self.files[".cursor/rules/nova.mdc"] = "# Nova"
        self.files["docs/separacao/nova.md"] = "# Nova"
        self.files["docs/integracao/nova.md"] = "# Nova"
        for key in ("nova.mdc", "separacao/nova.md", "integracao/nova.md"):
            self.expect_failure(key)

    def test_new_channels_in_code_and_guides(self):
        self.files["lib/a.dart"] += '\nconst event = "separacao.fila.resolver";'
        self.files["docs/integracao/fila.md"] += "\n`separacao.fila.listen`"
        self.expect_failure("canal sem índice separacao.fila.resolver")
        self.expect_failure("canal sem índice separacao.fila.listen")

    def test_duplicate_stale_or_misdirected_channel(self):
        self.files[SOCKET] += "\n| [Outro](README.md) | `separacao.fila` `separacao.antiga` |"
        self.expect_failure("canal repetido separacao.fila")
        self.expect_failure("canal fora do guia indicado separacao.fila")
        self.expect_failure("canal sem referência separacao.antiga")

    def test_skill_and_empty_guide(self):
        self.files[".agents/skills/example/SKILL.md"] = "# Guia\n[Seção](#inexistente)"
        self.files["docs/integracao/fila.md"] = "  \n"
        self.expect_failure("âncora inexistente #inexistente")
        self.expect_failure("documento vazio")

    def test_multiline_links_do_not_escape_validation(self):
        self.files[HOME] += "\n[Guia de\noperação](ausente.md)"
        self.expect_failure("mantenha o link em uma linha")

    def test_duplicate_alias_and_task(self):
        self.files[HOME] += '\n<a id="antigo"></a>\n<a id="antigo"></a>\n' + self.files[HOME].splitlines()[-1]
        self.expect_failure("âncora repetida antigo")
        self.expect_failure("tarefa repetida botão")

    def test_nested_cycle_without_entry(self):
        self.files["docs/nova/a.md"] = "[B](b.md)"
        self.files["docs/nova/b.md"] = "[A](a.md)"
        self.expect_failure("guia inacessível")
        self.files[HOME] += "\n[A](nova/a.md)"
        self.assertEqual(validate(self.files), [])

    def test_http_must_match_source_and_guide(self):
        self.files["lib/data/api.dart"] = "final url = '$_baseUrl/expedicao/login-app'; post(url); post('$url/qr');"
        self.files["docs/integracao/fila.md"] += "\n`POST /expedicao/login-app` `POST /expedicao/login-app/qr`"
        self.files[SOCKET] += "\n| [Login](integracao/fila.md) | `POST /expedicao/login-app` `POST /expedicao/login-app/qr` |"
        self.assertEqual(validate(self.files), [])
        self.files[SOCKET] = self.files[SOCKET].replace("/qr", "/errado")
        self.expect_failure("HTTP sem índice POST /expedicao/login-app/qr")
        self.expect_failure("HTTP fora do guia indicado POST /expedicao/login-app/errado")

    def test_http_query_is_not_a_new_route(self):
        self.files["lib/data/api.dart"] = "get('$_baseUrl/expedicao/novo?limit=10');"
        self.expect_failure("HTTP sem índice GET /expedicao/novo")
        self.files["docs/integracao/fila.md"] += "\n`GET /expedicao/novo?id=…`"
        self.files[SOCKET] += "\n| [API](integracao/fila.md) | `GET /expedicao/novo` |"
        self.assertEqual(validate(self.files), [])
        self.files["docs/integracao/fila.md"] += "\n`POST /expedicao/outro`"
        self.expect_failure("HTTP sem implementação POST /expedicao/outro")

    def test_instructions_require_a_body(self):
        for path in (".agents/skills/example/SKILL.md", RULES + "geral.mdc"):
            self.files[path] = "---\nname: example\ndescription: Teste\n---\n# Apenas título\n<!-- sem instruções -->"
            self.expect_failure(path + ": instrução sem conteúdo")

    def test_inline_references_in_project_instructions(self):
        self.files[RULE_INDEX] += "\n`lib/no_app_router.dart`"
        self.expect_failure("caminho local inexistente lib/no_app_router.dart")

    def test_channel_without_owner(self):
        self.files[SOCKET] += "\n| Sem guia | `separacao.fila.listen` |"
        self.expect_failure("canal fora do guia indicado separacao.fila.listen")

    def test_dynamic_listener_and_comments(self):
        self.files["lib/a.dart"] += """
        // 'separacao.ignorar'
        /* 'separacao.ignorar' */
        for (final action in ['novo']) {
          events.subscribe('conferencia.carrinho.$action.listen', callback);
        }
        """
        errors = "\n".join(validate(self.files))
        self.assertIn("canal sem índice conferencia.carrinho.novo.listen", errors)
        self.assertNotIn("ignorar", errors)

    def test_unknown_dynamic_event(self):
        self.files["lib/a.dart"] += "final event = 'separacao.$outra.listen';"
        self.expect_failure("evento dinâmico não reconhecido")


class ProjectTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.files = repository_files()

    def test_context(self):
        self.assertEqual(check_context(self.files), [])

    def test_forbidden_global_or_broad_rule(self):
        for name, old, new, error in [
            ("coding_style", "alwaysApply: false", "alwaysApply: true", "alwaysApply"),
            ("domain_layer", "lib/domain/", "lib/", "globs"),
            ("testing", "test/**/*.dart", "**/*.dart", "globs"),
            ("rules_index", "# Índice", "x" * 4000, "contexto excedido"),
            ("flutter_widgets", "# Flutter", "\n" * 100, "contexto excedido"),
        ]:
            with self.subTest(name=name):
                path = RULES + name + ".mdc"
                changed = self.files[path].replace(old, new, 1)
                self.assertIn(error, "\n".join(check_context({**self.files, path: changed})))

    def test_real_composed_contracts(self):
        errors = []
        channels, routes, guards = dart_contracts(self.files, errors)
        self.assertEqual(errors, [])
        self.assertEqual(guards, {"conferencia.item.consulta", "separacao.item.update", "separacao.item.insert"})
        self.assertTrue({"GET /usuarios", "POST /expedicao/login-app/qr", "POST /expedicao/login-app/fila/revogar",
                         "X-Fila", "X-Fila-Refresh"} <= routes)
        self.assertTrue({"separacao.carrinho.recuperar.itens.listen", "separacao.carrinho.separarTudo.listen",
                         "separacao.carrinho.salvar.resolver", "separacao.carrinho.cancelar.resolver",
                         "conferencia.carrinho.desagrupar.listen", "conferencia.carrinho.salvar.listen",
                         "separacao.falta.registro.resolver", "separacao.falta.correcao.resolver",
                         "separar.delete.listen", "carrinho.percurso.estagio.update.listen"} <= channels)
        self.assertNotIn("separacao.falta.contexto.resolver", channels)

    def test_public_anchors(self):
        for path, published in PUBLISHED.items():
            with self.subTest(path=path):
                self.assertFalse(set(published.split()) - anchors(self.files[path]))
        for path, text in self.files.items():
            if path.endswith((".md", ".mdc")) and path.startswith(("docs/", RULES, "README.md")):
                aliases = {a for _, line in markdown_lines(text) for a in ALIAS.findall(line)}
                self.assertFalse(aliases - set(PUBLISHED.get(path, "").split()), f"Atualize PUBLISHED para {path}")

    def test_critical_routes(self):
        self.assertEqual(route_errors(self.files), [])

    def test_sections_secondary_targets_and_exact_paths(self):
        for path, original, replacement in [
            (HOME, "#coleta-e-falta-de-estoque", "#fechamento-e-recuperação"),
            (PICKING, "#cobertura-qe", "#concorrência"),
            (PICKING, "separation_event_coordinator.dart", "picking_item_loader.dart"),
            (HOME, "qrcode_login_screen_test.dart", "camera_barcode_scanner_screen_test.dart"),
            (PICKING, "lib/data/repositories/scan_review.dart", "lib/other/scan_review.dart"),
        ]:
            with self.subTest(original=original):
                changed = self.files[path].replace(original, replacement, 1)
                self.assertTrue(route_errors({**self.files, path: changed}))

    def test_area_route_cannot_disappear(self):
        changed = "\n".join(line for line in self.files[HOME].splitlines() if not line.startswith("| Picking,"))
        self.assertTrue(route_errors({**self.files, HOME: changed}))

    def test_entry_is_part_of_context(self):
        entry = self.files["AGENTS.md"]
        for text in (entry + "\nexcesso" * 500, entry.replace("global_guardrails.mdc", "rules_index.mdc"), ""):
            self.assertTrue(check_context({**self.files, "AGENTS.md": text}))

    def test_globs_cover_actual_paths(self):
        path = RULES + "coding_style.mdc"
        for pattern in ("lib/data/services/**/*.dart", "docs/integracao/**/*.md"):
            body = self.files[path].replace("alwaysApply: false", f'globs: ["{pattern}"]')
            self.assertIn("globs", "\n".join(check_context({**self.files, path: body})))

    def test_guides_cannot_supply_missing_implementations(self):
        for path, old, new, name in [
            ("lib/data/services/cart_cancellation_events.dart", "('reabrir', ExpeditionSituation.separando),",
             "", "separacao.carrinho.reabrir.listen"),
            ("lib/domain/models/event_model/event_listener_model.dart", "insert, update, delete", "insert, update",
             "enum Event"),
            ("docs/integracao/login.md", "POST /expedicao/login-app/qr", "DELETE /expedicao/login-app/qr",
             "HTTP sem implementação DELETE"),
            ("lib/data/repositories/user_repository_impl.dart", "client.post(", "client.patch(",
             "HTTP sem índice PATCH /expedicao/login-app/qr"),
            (SOCKET, "Apenas proteção — caminhos", "Comandos — caminhos", "canal sem implementação"),
            (SOCKET, "Apenas referência —", "Recebidos —", "canal sem implementação conferencia.finalizar"),
        ]:
            with self.subTest(name=name):
                changed = self.files[path].replace(old, new, 1)
                self.assertIn(name, "\n".join(validate({**self.files, path: changed})))

    def test_missing_or_wrong_route(self):
        for name in ("F9, registro", "F11 no desktop", "Gravar SP", "Salvar o carrinho", "Abertura manual"):
            with self.subTest(name=name):
                text = self.files[PICKING]
                row = next(line for line in text.splitlines() if line.startswith("| " + name))
                for change in ("", row + "\n" + row, "| " + name + " | [Guia](../integracao/login.md) | "
                               "[Tela](../../lib/ui/screens/profile_screen.dart) | "
                               "[Teste](../../test/presentation/viewmodels/profile_viewmodel_test.dart) |"):
                    self.assertTrue(route_errors({**self.files, PICKING: text.replace(row, change)}))


# Identificadores públicos mantidos mesmo quando nenhum link interno os utiliza.
PUBLISHED = {
    ".cursor/rules/coding_style.mdc": """escopo""",
    ".cursor/rules/flutter_widgets.mdc": """escopo reutilizacao-e-especializacao referencias-cruzadas""",
    ".cursor/rules/global_guardrails.mdc": """escopo guardrails-do-repositorio referencias""",
    ".cursor/rules/shared_components.mdc": """escopo implementacao referencias""",
    ".cursor/rules/ui_ux_design.mdc": """escopo referencias-cruzadas""",
    "README.md": """pre-requisitos configuracao""",
    "docs/README.md": """documentação-do-coletor operar-e-homologar""",
    "docs/socket.md": """login-e-usuários consultas-e-atualizações-parciais cancelamento-da-separação-pelo-erp
        f12-do-documento-de-separação f12-do-documento-de-conferência-em-outro-coletor
        f10-e-cancelamento-de-conferência-em-outro-coletor erros-e-emergência abertura-transacional
        f7-e-f8-por-setor-em-outro-coletor recuperação-de-sp-e-f9 exclusão-física-e-saldo
        bipagem-individual recuperação-pelo-f11-do-desktop salvamento-transacional
        pré-requisitos-por-operação falta-de-estoque-no-exp registro-e-correção gravação-sem-resposta
        cancelamento-de-qe-e-do-carrinho cancelamento-no-servidor-1140""",
}
