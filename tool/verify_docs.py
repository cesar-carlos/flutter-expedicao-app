"""Valida os índices Markdown do coletor sem rede, SDK ou dependências externas."""

from __future__ import annotations

import posixpath
import re
import subprocess
from collections import Counter, defaultdict
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
RULES = ".cursor/rules/"
RULE_INDEX = RULES + "rules_index.mdc"
SOCKET = "docs/socket.md"
HOME = "docs/README.md"
PICKING = "docs/separacao/README.md"
TABLES = {HOME, PICKING}
GUIDES = ("docs/integracao/", "docs/proxima_separacao/")
LINK = re.compile(r"\[[^\]]*\]\(([^)]*)\)")
RULE = re.compile(r"`([\w-]+\.mdc)`")
CODE = re.compile(r"`([^`\n]+)`")
CHANNEL = (
    r"(?:(?:separacao|separar|conferencia|conferir|servidor)(?:\.[a-zA-Z]\w*)+"
    r"|(?:carrinho|expedicao|estoque|setor)(?:\.\w+)*\.(?:consulta|select|insert|update|delete|listen))"
)
LITERAL = re.compile(r"""['"](""" + CHANNEL + r""")['"]""")


def repository_files() -> dict[str, str]:
    # Use a grafia do Git inclusive no Windows. Não leia o conteúdo de arquivos de ambiente.
    paths = subprocess.check_output(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"], cwd=ROOT
    ).decode("utf8").split("\0")
    files = {}
    for name in paths:
        if not name or (ROOT / name).is_symlink() or not (ROOT / name).is_file():
            continue
        document = name.endswith((".md", ".mdc")) and name.startswith(
            ("docs/", RULES, "README.md", "AGENTS.md", "android/", "lib/", "test/")
        )
        source = name.startswith("lib/") and name.endswith(".dart")
        files[name] = (ROOT / name).read_text(encoding="utf8") if document or source else ""
    return files


def markdown_lines(text: str):
    fence = None
    for number, line in enumerate(text.splitlines(), 1):
        marker = re.match(r"^\s{0,3}(`{3,}|~{3,})", line)
        if marker:
            if not fence:
                fence = marker[1]
            elif marker[1].startswith(fence):
                fence = None
        elif not fence:
            yield number, line


def anchors(text: str) -> set[str]:
    names = set()
    for _, line in markdown_lines(text):
        names.update(re.findall(r"""<a\s+(?:id|name)=["']([^"']+)["']""", line))
        heading = re.match(r"^#{1,6}\s+(.+)", line)
        if heading:
            label = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", heading[1])
            base = re.sub(r"[^\w -]", "", label.strip().lower()).replace(" ", "-")
            slug = base
            suffix = 0
            while slug in names:
                suffix += 1
                slug = f"{base}-{suffix}"
            names.add(slug)
    return names


def resolve(path: str, url: str) -> str:
    dest = unquote(url.split("#")[0].split("?")[0])
    return posixpath.normpath(posixpath.join(posixpath.dirname(path), dest)) if dest else path


def check_row(path, line, test_paths):
    cells = line.strip("|").split("|")
    if cells[0].strip() in {"Ajuste", "---"}:
        return None
    links = [[resolve(path, url) for url in LINK.findall(cell)] for cell in cells[1:]]
    if len(cells) == 2 and path == HOME:
        if not links[0] or not all(t.endswith(".md") for t in links[0]):
            return "rota de leitura inválida"
        return None
    if len(cells) != 4 or not cells[0].strip() or not all(links):
        return "informe guia, código e teste focado"
    guides, sources, tests = links
    if not all(t.endswith((".md", ".mdc")) for t in guides):
        return "guia inválido"
    if not all(t.startswith("lib/") and (t.endswith(".dart") or "." not in t) for t in sources):
        return "implementação fora de lib/ ou sem código Dart"
    if not all(t in test_paths and t.startswith("test/") for t in tests):
        return "teste focado inválido"
    return None


def validate(files: dict[str, str]) -> list[str]:
    errors = []
    docs = {p: s for p, s in files.items() if p.endswith((".md", ".mdc")) and s}
    headings = {p: anchors(s) for p, s in docs.items()}
    folders = {d.as_posix() for path in files for d in Path(path).parents}
    tests = {p for p in files if p.startswith("test/") and p.endswith("_test.dart")}
    test_paths = tests | {d.as_posix() for p in tests for d in Path(p).parents}
    linked = defaultdict(set)
    channels = Counter()
    required = set()
    rows = Counter()

    for index in sorted(TABLES | {RULE_INDEX, SOCKET}):
        if index not in docs:
            errors.append(f"{index}: índice ausente ou vazio")

    for path, text in docs.items():
        for n, line in markdown_lines(text):
            where = f"{path}:{n}"
            if path.startswith(RULES):
                for rule in RULE.findall(line):
                    if RULES + rule not in docs:
                        errors.append(f"{where}: regra inexistente {rule}")

            targets = []
            for link in LINK.findall(CODE.sub("", line)):
                if re.match(r"^(?:https?://|mailto:)", link):
                    continue
                anchor = link.partition("#")[2]
                target = resolve(path, link)
                targets.append(target)
                linked[path].add(target)
                if not link or (target not in files and target not in folders):
                    errors.append(f"{where}: destino inexistente {link}")
                elif anchor and unquote(anchor) not in headings.get(target, set()):
                    errors.append(f"{where}: âncora inexistente {link}")
                elif target.startswith("test/") and target in folders and target not in test_paths:
                    errors.append(f"{where}: pasta sem testes {target}")

            if path in TABLES and line.startswith("|"):
                error = check_row(path, line, test_paths)
                if error:
                    errors.append(f"{where}: {error}")
                elif "| Ajuste |" not in line and "| ---" not in line and line.count("|") == 5:
                    rows[path] += 1

            if path == SOCKET and line.startswith("|"):
                for token in CODE.findall(line):
                    if re.fullmatch(CHANNEL, token):
                        channels[token] += 1
                        if targets and not any(token in CODE.findall(docs.get(t, "")) for t in targets):
                            errors.append(f"{where}: canal fora do guia indicado {token}")
            if path.startswith(GUIDES):
                required.update(t for t in CODE.findall(line) if re.fullmatch(CHANNEL, t))

        for n, line in enumerate(text.splitlines(), 1):
            if line.strip().startswith("flutter test "):
                for arg in line.split()[2:]:
                    if arg.startswith("test/") and arg.rstrip("/") not in test_paths:
                        errors.append(f"{path}:{n}: teste inexistente {arg}")

    for path in TABLES:
        if not rows[path]:
            errors.append(f"{path}: nenhuma implementação indexada")
    indexed_rules = set(RULE.findall(docs.get(RULE_INDEX, "")))
    for path, text in files.items():
        if path.startswith(RULES) and path.endswith(".mdc") and path != RULE_INDEX:
            if path.removeprefix(RULES) not in indexed_rules:
                errors.append(f"{RULE_INDEX}: regra sem índice {path}")
        if path.startswith(GUIDES) and path.endswith(".md") and path not in linked[SOCKET]:
            errors.append(f"{SOCKET}: guia sem índice {path}")
        if path.startswith("docs/separacao/") and path.endswith(".md") and path != PICKING:
            if path not in linked[PICKING]:
                errors.append(f"{PICKING}: guia sem índice {path}")
        if path.startswith("lib/") and path.endswith(".dart"):
            required.update(LITERAL.findall(text))

    for entry in docs:
        top_level = posixpath.dirname(entry) == "docs" and entry != HOME
        if (top_level or entry == PICKING) and entry not in linked[HOME]:
            errors.append(f"{HOME}: índice sem acesso {entry}")
    for key in sorted(required - channels.keys()):
        errors.append(f"{SOCKET}: canal sem índice {key}")
    for key, count in channels.items():
        if count > 1:
            errors.append(f"{SOCKET}: canal repetido {key}")
        if key not in required:
            errors.append(f"{SOCKET}: canal sem referência {key}")
    return errors


if __name__ == "__main__":
    failures = validate(repository_files())
    if failures:
        raise SystemExit("\n".join(failures))
    print("OK - links, âncoras, índices de implementação, testes, regras e canais.")
