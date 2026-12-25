"""Exercita o verificador em memória e as rotas críticas dos índices publicados."""

import unittest
from pathlib import PurePosixPath

from doc_contracts import dart_contracts
from doc_policy import check_context

from verify_docs import (
    ALIAS, HOME, LINK, PICKING, RULE_INDEX, RULES, SOCKET, anchors,
    markdown_lines, repository_files, resolve, validate,
)


class IndexTests(unittest.TestCase):
    def setUp(self):
        table = "| Ajuste | [Guia](#ação) | [Código](../lib/a.dart) | [Teste](../test/a_test.dart) |"
        self.files = {
            RULE_INDEX: "`geral.mdc`",
            ".cursor/rules/geral.mdc": "# Geral",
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
        self.files["lib/data/api.dart"] = "final url = '$_baseUrl/expedicao/login-app'; post('$url/qr');"
        self.files["docs/integracao/fila.md"] += "\n`POST /expedicao/login-app` `POST /expedicao/login-app/qr`"
        self.files[SOCKET] += "\n| [Login](integracao/fila.md) | `/expedicao/login-app` `/expedicao/login-app/qr` |"
        self.assertEqual(validate(self.files), [])
        self.files[SOCKET] = self.files[SOCKET].replace("/qr", "/errado")
        self.expect_failure("HTTP sem índice /expedicao/login-app/qr")
        self.expect_failure("HTTP fora do guia indicado /expedicao/login-app/errado")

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
        channels, routes = dart_contracts(self.files, errors)
        self.assertEqual(errors, [])
        self.assertTrue({"/usuarios", "/expedicao/login-app/qr", "/expedicao/login-app/fila/revogar",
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

    def test_every_implementation_has_a_navigation_test(self):
        for path, contracts in ROUTES.items():
            for _, line in markdown_lines(self.files[path]):
                if line.startswith("|") and line.count("|") == 5 and LINK.search(line):
                    task = line.split("|")[1]
                    self.assertTrue(any(label in task for label, *_ in contracts), task)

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


# Uma assinatura por tarefa crítica. Confira o destino de cada coluna,
# independentemente da legenda ou da ordem das linhas.
def route_errors(files):
    errors = []
    for path, contracts in ROUTES.items():
        rows = [line.strip("|").split("|") for _, line in markdown_lines(files[path])
                if line.startswith("|") and line.count("|") == 5]
        for label, guide, source, test in contracts:
            matches = [row for row in rows if label in row[0]]
            if len(matches) != 1:
                errors.append(f"{path}: {label} aparece {len(matches)} vezes")
                continue
            for expected, cell in zip((guide, source, test), matches[0][1:]):
                actual = {PurePosixPath(resolve(path, url)).name for url in LINK.findall(cell)}
                if expected not in actual:
                    errors.append(f"{path}: {label} precisa de {expected}")
    return errors


ROUTES = {
    HOME: [
        ("QR, Base64", "login.md", "system_qrcode_data.dart", "system_qrcode_data_test.dart"),
        ("Login manual", "login.md", "login_user_usecase.dart", "login_user_usecase_test.dart"),
        ("cadastro por QR", "login.md", "register_via_qrcode_usecase.dart", "register_via_qrcode_usecase_test.dart"),
        ("CaixaOperador", "login.md", "user_selection_viewmodel.dart", "user_selection_integration_contract_test.dart"),
        ("Edição de perfil", "login.md", "profile_viewmodel.dart", "profile_viewmodel_test.dart"),
        ("Troca de operador", "sessao.md", "user_session_service.dart", "user_session_integrity_test.dart"),
        ("Revalidação do perfil", "sessao.md", "auth_viewmodel.dart", "auth_viewmodel_test.dart"),
        ("revogação", "sessao.md", "queue_revocations.dart", "queue_revocations_test.dart"),
        ("Tema, responsividade", "shared_components.mdc", "common", "shared_controls_test.dart"),
        ("Avisos, sessão", "emergencia.md", "servidor_emergencia_host.dart", "servidor_emergencia_host_test.dart"),
        ("Leitor físico", "scanner-broadcast-android.md", "barcode_scanner_service.dart", "barcode_scanner_service_test.dart"),
        ("Transporte Socket.IO", "socket.md", "socket_request_helper.dart", "socket_request_helper_test.dart"),
        ("Atualização do aplicativo", "app-update.md", "app_update_repository_impl.dart", "check_app_update_usecase_test.dart"),
        ("Configuração do scanner", "scanner-broadcast-android.md", "scanner_config_form.dart", "scanner_config_form_test.dart"),
        ("Câmera de códigos", "scanner-broadcast-android.md", "camera_barcode_scanner_screen.dart", "camera_barcode_scanner_screen_test.dart"),
        ("Impressora", "impressao.md", "printer_preferences_controller.dart", "config_viewmodel_printer_test.dart"),
    ],
    PICKING: [
        ("Lista e filtros", "consultas.md", "separation_viewmodel.dart", "separation_viewmodel_test.dart"),
        ("Carrinho de outro", "cart-validation-service.md", "cart_validation_service.dart", "cart_validation_service_test.dart"),
        ("Ordem, setor", "product-ordering-logic.md", "picking_item_loader.dart", "picking_item_loader_test.dart"),
        ("Bipagem, foco", "picking-implementation-analysis.md", "picking_card_scan.dart", "picking_scanner_policy_test.dart"),
        ("Oferta de salvamento", "auto-save-implementation.md", "picking_flow_controller.dart", "separation_dialog_navigation_test.dart"),
        ("botão", "regras_negocio_e_implementacao.md", "separation_screen.dart", "separation_screen_not_linked_test.dart"),
        ("atribuição", "regras_negocio_e_implementacao.md", "next_separation_user_usecase.dart", "next_separation_user_usecase_test.dart"),
        ("retomada e reconexão", "regras_negocio_e_implementacao.md", "next_separation_coordinator.dart", "next_separation_coordinator_test.dart"),
        ("Abertura manual", "regras_negocio_e_implementacao.md", "separation_user_link_coordinator.dart", "resolve_separation_user_link_usecase_test.dart"),
        ("Autorização por vínculo", "regras_negocio_e_implementacao.md", "check_separation_user_sector_link_usecase.dart", "check_separation_user_sector_link_usecase_test.dart"),
        ("Conclusão do setor", "regras_negocio_e_implementacao.md", "check_separation_user_sector_completion_usecase.dart", "check_separation_user_sector_completion_usecase_test.dart"),
        ("Iniciar documento", "abertura.md", "add_cart_usecase.dart", "add_cart"),
        ("Cancelamento ERP", "cancelamento-erp.md", "separation_cancellation_lock.dart", "separation_cancellation_lock_test.dart"),
        ("F11", "recuperacao-f11.md", "recovery_blocks_query.dart", "separation_access_test.dart"),
        ("Prateleira", "picking-implementation-analysis.md", "shelf_scanning_service.dart", "shelf_scanning_service_test.dart"),
        ("Teclado", "picking-implementation-analysis.md", "keyboard_toggle_controller.dart", "keyboard_toggle_controller_test.dart"),
        ("Gravar SP", "bipagem.md", "add_item_separation_usecase.dart", "add_item_separation_usecase_test.dart"),
        ("F7 e F8", "lotes-setor.md", "cart_cancellation_events.dart", "cart_cancellation_events_test.dart"),
        ("F9, registro", "falta-estoque.md", "stock_shortage_use_case.dart", "stock_shortage_use_case_test.dart"),
        ("F9, registro", "bipagem-f9.md", "stock_shortage_screen.dart", "stock_shortage_screen_test.dart"),
        ("cálculo local", "picking-implementation-analysis.md", "stock_shortage_coverage.dart", "stock_shortage_coverage_test.dart"),
        ("reconciliação da cobertura", "recuperacao-sp-f9.md", "scan_review.dart", "pending_scans_test.dart"),
        ("Resposta perdida", "recuperacao-sp-f9.md", "stock_shortage_pending_store.dart", "stock_shortage_pending_store_test.dart"),
        ("Lixeira de leitura", "bipagem.md", "delete_item_separation_usecase.dart", "delete_item_separation_usecase_test.dart"),
        ("Lixeira de falta", "cancelamento-carrinho.md", "cancel_cart_usecase.dart", "cancel_cart_usecase_test.dart"),
        ("Salvar o carrinho", "salvamento.md", "save_separation_cart_usecase.dart", "save_separation_cart_rollback_test.dart"),
        ("Impressão", "impressao.md", "separation_print_coordinator.dart", "print_expedition_ticket_usecase_test.dart"),
        ("Cancelar o carrinho", "cancelamento-carrinho.md", "cancel_cart_usecase.dart", "cancel_cart"),
        ("F6 no desktop", "reabertura.md", "cart_edit_guard.dart", "cart_cancellation_events_test.dart"),
        ("agrupamento CO", "pendencias-carrinho.md", "pending_cart_store.dart", "pending_cart_store_test.dart"),
        ("F12 do documento SE", "finalizacao-separacao.md", "save_separation_usecase.dart", "save_separation_usecase_test.dart"),
        ("F10", "conferencia.md", "document_finalization_events.dart", "document_finalization_guard_test.dart"),
    ],
}
