"""Escopo de regras do Cursor e limites de leitura por tipo de tarefa."""

import json
import re
from pathlib import PurePosixPath

GLOBAL = {"global_guardrails", "rules_index"}
# Limites por arquivo associado. O orçamento de uma tarefa é a soma dos
# limites da entrada, das duas regras globais e dos escopos pertinentes.
BUDGET = {
    "AGENTS.md": (12, 600),
    "global_guardrails": (25, 1150),
    "rules_index": (38, 2050),
    "dart_tooling": (15, 650),
    "dependencies_patterns": (65, 2800),
    "domain_layer": (60, 2000),
    "testing": (85, 2900),
    "ui_ux_design": (100, 3300),
    "flutter_widgets": (100, 3700),
    "shared_components": (55, 2000),
    "rules_authoring": (90, 4700),
}


def expected_rules(path):
    """Política independente dos globs declarados, aplicada a cada arquivo."""
    names = GLOBAL.copy()
    if path == "AGENTS.md" or (path.startswith((".cursor/", ".agents/skills/")) and path.endswith(".md")) or (
        path.startswith(".cursor/rules/") and path.endswith(".mdc")
    ):
        names.add("rules_authoring")
    if path == "pubspec.yaml":
        names.add("dependencies_patterns")
    if not path.endswith(".dart") or not path.startswith(("lib/", "test/", "integration_test/", "tool/")):
        return names
    names.add("dart_tooling")
    if path.startswith(("test/", "integration_test/")):
        names.add("testing")
    if path.startswith(("lib/core/network/", "lib/core/routing/", "lib/di/")):
        names.add("dependencies_patterns")
    if path.startswith("lib/domain/"):
        names.add("domain_layer")
    if path.startswith("lib/core/theme/"):
        names.add("ui_ux_design")
    if path.startswith("lib/ui/widgets/common/"):
        names.add("shared_components")
    if any(path.startswith("lib/ui/" + folder + "/") and path.endswith(suffix + ".dart")
           for folder, suffix in (("screens", "_screen"), ("widgets", "_widget"), ("wrappers", "_wrapper"))):
        names.add("flutter_widgets")
    return names


def check_entry(files, errors):
    entry = files.get("AGENTS.md", "")
    links = re.findall(r"\]\(([^)]+)\)", entry)
    required = [".cursor/rules/global_guardrails.mdc", ".cursor/rules/rules_index.mdc",
                "docs/README.md", ".cursor/rules/rules_authoring.mdc"]
    if links != required:
        errors.append("AGENTS.md: restaure os quatro links de entrada na ordem de leitura")
    for path in files:
        if path.endswith("/AGENTS.md"):
            errors.append(f"{path}: instruções adicionais fora do orçamento de contexto")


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

    check_entry(files, errors)
    for name, (max_lines, max_chars) in BUDGET.items():
        text = files.get("AGENTS.md", "") if name == "AGENTS.md" else rules.get(name, ("", []))[0]
        if not text:
            errors.append(f"{name}: instrução obrigatória ausente")
        elif len(text.splitlines()) > max_lines or len(text) > max_chars:
            errors.append(f"{name}: contexto excedido (limite de {max_lines} linhas e {max_chars} caracteres)")

    # Agrupe diagnósticos iguais para não listar centenas de arquivos.
    mismatches = {}
    for path in sorted(files):
        loaded = {name for name, (_, patterns) in rules.items()
                  if name in GLOBAL or any(g.fullmatch(path) for g in patterns)}
        for name in expected_rules(path) ^ loaded:
            reason = "inesperada" if name in loaded else "ausente"
            mismatches.setdefault((name, reason), []).append(path)
    for (name, reason), paths in mismatches.items():
        errors.append(f"{name}: confira globs, regra {reason} em {len(paths)} arquivo(s), exemplo {paths[0]}")
    return errors
