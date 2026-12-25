"""Exercita o verificador em memória e as rotas críticas dos índices publicados."""

import unittest

from verify_docs import HOME, PICKING, RULE_INDEX, SOCKET, repository_files, validate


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


class RoutingTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        files = repository_files()
        cls.rows = [row for path in (HOME, PICKING) for row in files[path].splitlines() if row.startswith("|")]

    def assert_route(self, label, implementation, test):
        matches = [row for row in self.rows if label in row.split("|")[1] and implementation in row and test in row]
        self.assertEqual(len(matches), 1, f"Verifique o caminho para {label} em {implementation}")

    def test_separate_physical_deletion_and_shortage_cancellation(self):
        self.assert_route("SP", "delete_item_separation_usecase.dart", "delete_item_separation_usecase_test.dart")
        self.assert_route("QE", "cancel_cart_usecase.dart", "cancel_cart_usecase_test.dart")

    def test_queue_button_assignment_and_resume(self):
        self.assert_route("botão", "separation_screen.dart", "separation_screen_not_linked_test.dart")
        self.assert_route("atribuição", "next_separation_user_usecase.dart", "next_separation_user_usecase_test.dart")
        self.assert_route("retomada", "next_separation_coordinator.dart", "next_separation_coordinator_test.dart")

    def test_other_workflows(self):
        self.assert_route("Impressão", "separation_print_coordinator.dart", "print_expedition_ticket_usecase_test.dart")
        self.assert_route("Impressora", "printer_preferences_controller.dart", "config_viewmodel_printer_test.dart")
        self.assert_route("Prateleira", "shelf_scanning_service.dart", "shelf_scanning_service_test.dart")
        self.assert_route("Teclado", "keyboard_toggle_controller.dart", "keyboard_toggle_controller_test.dart")
        self.assert_route("perfil", "profile_viewmodel.dart", "profile_viewmodel_test.dart")
