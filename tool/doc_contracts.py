"""Extrai os formatos de rota e de evento usados pelo coletor, sem executar Dart."""

import re

CHANNEL = (
    r"(?:(?:separacao|separar|conferencia|conferir|servidor)(?:\.[a-zA-Z]\w*)+"
    r"|(?:carrinho|expedicao|estoque|setor)(?:\.\w+)*\.(?:consulta|select|insert|update|delete|listen))"
)
HTTP = re.compile(r"/[\w/-]+|X-Fila(?:-Refresh)?")
# Preserve // em URLs e as aspas internas do operador ternário interpolado.
TOKENS = re.compile(
    r"""//[^\n]*|/\*.*?\*/|(?P<quote>['"])(?P<value>(?:\\.|[$]\{[^{}\n]*\}|(?!(?P=quote))[^\n\\])*)(?P=quote)""",
    re.S,
)
LOOP = re.compile(
    r"for\s*\(final\s+(?:action|\(action,\s*\w+\))\s+in\s+\[(.*?)\]\s*\)\s*\{\s*events\.subscribe\(\s*"
    r"""['"]([\w.]+)\.\$action\.listen['"]""", re.S,
)
PATH = re.compile(r"(\$\w+|\$\{[\w.]+\})?(/[\w/-]+)")


def http_routes(value):
    """Aceita também `POST /rota?param=…` e `X-Fila: 1` nos guias."""
    return set(re.findall(r"(?:^| )(/[\w/-]+|X-Fila(?:-Refresh)?)(?=$|[?: ])", value))


def dart_contracts(files, errors):
    channels, routes = set(), set()
    for path, source in files.items():
        if not path.startswith("lib/") or not path.endswith(".dart"):
            continue
        literals = {m["value"] for m in TOKENS.finditer(source) if m["quote"]}
        channels.update(v for v in literals if re.fullmatch(CHANNEL, v))
        if path.startswith("lib/data/"):
            for value in literals:
                if value.startswith("X-Fila"):
                    routes.add(value)
                match = PATH.fullmatch(value)
                if match:
                    base, endpoint = match.groups()
                    if base in ("$url", "$loginUrl"):
                        endpoint = "/expedicao/login-app" + endpoint
                    routes.add(endpoint)

        if not any("$" in v and v.endswith((".listen", ".resolver")) for v in literals):
            continue
        code = TOKENS.sub(lambda m: m[0] if m["quote"] else " ", source)
        loops = list(LOOP.finditer(code))
        if code.count(".$action.listen") != len(loops):
            errors.append(f"{path}: lista de ações dinâmica não reconhecida")
        for loop in loops:
            actions = re.findall(r"""['"]([\w.]+)['"]""", loop[1])
            if not actions:
                errors.append(f"{path}: lista de ações vazia")
            channels.update(f"{loop[2]}.{action}.listen" for action in actions)

        for value in literals:
            if "$" not in value or not value.endswith((".listen", ".resolver")):
                continue
            if value.endswith(".$action.listen"):
                continue
            if value == "$_eventPrefix.${listener.event.name}.listen":
                di = files.get("lib/di/modules/socket_module.dart", "")
                prefixes = re.findall(r"""EventGenericRepositoryImpl\(\s*locator<EventService>\(\),\s*['"]([\w.]+)['"]""", di)
                if not prefixes:
                    errors.append(f"{path}: prefixos CRUD não encontrados")
                for prefix in prefixes:
                    channels.update(f"{prefix}.{action}.listen" for action in ("insert", "update", "delete"))
            elif value == "${command.event}.resolver":
                allowed = re.search(r"\{([^{}]*)\}\.contains\(command\.event\)", code)
                events = re.findall(r"separacao\.falta\.\w+", allowed[1]) if allowed else []
                if not events:
                    errors.append(f"{path}: comandos de falta não encontrados")
                channels.update(v + ".resolver" for v in events)
            elif match := re.fullmatch(r"""([\w.]+)\.\$\{\w+\s*\?\s*['"](\w+)['"]\s*:\s*['"](\w+)['"]\}\.resolver""", value):
                channels.update(f"{match[1]}.{action}.resolver" for action in match.groups()[1:])
            else:
                errors.append(f"{path}: evento dinâmico não reconhecido {value}")
    return channels, routes
