"""Escopo de regras do Cursor e limites de leitura por tipo de tarefa."""

import json
import re
from pathlib import PurePosixPath

GLOBAL = {"global_guardrails", "rules_index"}
# Arquivos representativos, inclusive casos de sobreposição. O limite inclui
# o cabeçalho das regras, mas não inclui o código ou guias abertos sob demanda.
PROFILES = {
    "docs/README.md": ("", 75, 3300),
    "README.md": ("", 75, 3300),
    "tool/verify_docs.py": ("", 75, 3300),
    "AGENTS.md": ("rules_authoring", 165, 7800),
    ".agents/skills/exemplo/SKILL.md": ("rules_authoring", 165, 7800),
    ".cursor/rules/exemplo.mdc": ("rules_authoring", 165, 7800),
    "pubspec.yaml": ("dependencies_patterns", 145, 6200),
    "tool/example.dart": ("dart_tooling", 90, 4000),
    "lib/data/repositories/a.dart": ("dart_tooling", 90, 4000),
    "lib/presentation/viewmodels/a.dart": ("dart_tooling", 90, 4000),
    "lib/domain/models/a.dart": ("dart_tooling domain_layer", 150, 6000),
    "lib/core/theme/a.dart": ("dart_tooling ui_ux_design", 190, 7200),
    "lib/core/network/a.dart": ("dart_tooling dependencies_patterns", 155, 6700),
    "lib/core/routing/a.dart": ("dart_tooling dependencies_patterns", 155, 6700),
    "lib/di/modules/a.dart": ("dart_tooling dependencies_patterns", 155, 6700),
    "lib/ui/screens/a_screen.dart": ("dart_tooling flutter_widgets", 190, 7600),
    "lib/ui/wrappers/a_wrapper.dart": ("dart_tooling flutter_widgets", 190, 7600),
    "lib/ui/widgets/card_picking/a.dart": ("dart_tooling", 90, 4000),
    "lib/ui/widgets/common/a.dart": ("dart_tooling shared_components", 145, 5950),
    "lib/ui/widgets/common/a_widget.dart": ("dart_tooling shared_components flutter_widgets", 240, 9600),
    "test/a_test.dart": ("dart_tooling testing", 175, 6800),
    "integration_test/a_test.dart": ("dart_tooling testing", 175, 6800),
}


def glob_regex(pattern):
    # Subconjunto do repositório: * dentro de um componente e **/ recursivo.
    if not re.fullmatch(r"(?:[\w.*-]+/)*[\w.*-]+", pattern) or "**" in pattern.replace("**/", ""):
        raise ValueError(f"glob não suportado {pattern}")
    return re.compile(re.escape(pattern).replace(r"\*\*/", "(?:[^/]+/)*").replace(r"\*", "[^/]*"))


def check_context(files):
    errors = []
    rules = {}
    for path, text in files.items():
        if not path.startswith(".cursor/rules/") or not path.endswith(".mdc"):
            continue
        name = PurePosixPath(path).stem
        try:
            header = re.match(r"\A---\n(.*?)\n---\n", text, re.S)
            if not header:
                raise ValueError("cabeçalho ausente")
            fields = {}
            for line in header[1].splitlines():
                key, sep, value = line.partition(":")
                if not sep or key not in ("description", "alwaysApply", "globs") or key in fields:
                    raise ValueError(f"campo inválido ou repetido {key}")
                fields[key] = value.strip()
            active = fields.get("alwaysApply", "false")
            if active not in ("true", "false") or (active == "true") != (name in GLOBAL):
                raise ValueError("alwaysApply incompatível com o escopo")
            patterns = json.loads(fields.get("globs", "[]"))
            if not isinstance(patterns, list) or not all(isinstance(p, str) for p in patterns):
                raise ValueError("globs exige uma lista de caminhos")
            if "globs" in fields and (not patterns or name in GLOBAL):
                raise ValueError("globs vazio ou em regra global")
            rules[name] = (text, [glob_regex(p) for p in patterns])
        except ValueError as exc:
            errors.append(f"{path}: {exc}")

    for example, (specific, max_lines, max_chars) in PROFILES.items():
        loaded = {name: text for name, (text, patterns) in rules.items()
                  if name in GLOBAL or any(g.fullmatch(example) for g in patterns)}
        expected = GLOBAL | set(specific.split())
        if expected != loaded.keys():
            errors.append(f"{example}: confira globs de {sorted(expected ^ loaded.keys())}")
        lines = sum(len(text.splitlines()) for text in loaded.values())
        chars = sum(map(len, loaded.values()))
        if lines > max_lines or chars > max_chars:
            errors.append(f"{example}: contexto excedido ({lines}/{max_lines} linhas, {chars}/{max_chars} caracteres)")
    return errors
