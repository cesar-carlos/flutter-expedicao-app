"""Extrai os formatos de rota e de evento usados pelo coletor, sem executar Dart."""

import re

CHANNEL = (
    r"(?:(?:separacao|separar|conferencia|conferir|servidor)(?:\.[a-zA-Z]\w*)+"
    r"|(?:carrinho|expedicao|estoque|setor)(?:\.\w+)*\.(?:consulta|select|insert|update|delete|listen))"
)
HTTP = re.compile(r"(?:GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS) /[\w./-]+(?:\?.*)?|X-Fila(?:-Refresh)?")
REFERENCE = {"conferencia.finalizar", "conferir.consulta.listen", "conferir.insert.listen", "conferir.item.insert.listen"}
GUARDS = ("active_separations.dart", "recovery_blocks.dart", "socket_request_helper.dart")
# Preserve // em URLs e as aspas internas do operador ternário interpolado.
TOKENS = re.compile(
    r"""//[^\n]*|/\*.*?\*/|(?P<quote>['"])(?P<value>(?:\\.|[$]\{[^{}\n]*\}|(?!(?P=quote))[^\n\\])*)(?P=quote)""",
    re.S,
)
LOOP = re.compile(
    r"for\s*\(final\s+(?:action|\(action,\s*\w+\))\s+in\s+\[(.*?)\]\s*\)\s*\{\s*events\.subscribe\(\s*"
    r"""['"]([\w.]+)\.\$action\.listen['"]""", re.S,
)
CALL = re.compile(
    r"(?<![\w.])(?:(?:_?dio|client)\s*\.\s*)?(get|post|put|patch|delete|head|options)"
    r"(?:<[^;()]*>)?\s*\(\s*([^,;)]+)"
)
ASSIGNMENT = re.compile(r"""(?:final|const)\s+(?:String\s+)?(\w+)\s*=\s*['"]([^'"]+)['"]""")


def http_routes(value):
    """Compara o método e o caminho, sem os valores da consulta."""
    value = value.partition(":")[0] if value.startswith("X-Fila") else value
    if HTTP.fullmatch(value):
        return {value.partition("?")[0]}
    return set()


def http_calls(code, path, errors):
    """Chamadas do serviço do ERP. O cliente GitHub tem outra origem."""
    if path.endswith("/github_api_service.dart"):
        return set()
    routes = set()
    variables = {"_baseUrl": "", "DioConfig.baseUrl": ""}
    login = re.search(r"""QueueRevocations\(\s*DioConfig\.instance,\s*['"]([^'"]+)['"]""", code)
    if login:
        variables["loginUrl"] = login[1]
    assignments = iter(ASSIGNMENT.finditer(code))
    assignment = next(assignments, None)
    for call in CALL.finditer(code):
        if re.fullmatch(r"\w+Model\s+entity", call[2]):
            continue  # Declaração do método delete de um repositório CRUD.
        while assignment and assignment.start() < call.start():
            variables[assignment[1]] = assignment[2]
            assignment = next(assignments, None)
        # O POST de autenticação usa um ternário para o QR.
        arguments = re.split(r"\s+:\s+", re.sub(r"^.*?\s+\?\s+", "", call[2]))
        for argument in arguments:
            value = variables.get(argument.strip(), argument.strip().strip("'\""))
            for _ in range(3):
                prefix = re.match(r"\$(?:\{([\w.]+)\}|(\w+))", value)
                if not prefix:
                    break
                name = prefix[1] or prefix[2]
                if name not in variables:
                    break
                value = variables[name] + value[prefix.end():]
            endpoint = call[1].upper() + " " + value.partition("?")[0]
            if not HTTP.fullmatch(endpoint):
                errors.append(f"{path}: chamada HTTP não reconhecida na linha {code.count(chr(10), 0, call.start())+1}")
            else:
                routes.add(endpoint)
    return routes


def without_comments(source):
    return TOKENS.sub(lambda match: match[0] if match["quote"] else " ", source)


def generic_listeners(files, errors):
    di = without_comments(files.get("lib/di/modules/socket_module.dart", ""))
    prefixes = re.findall(r"""EventGenericRepositoryImpl\(\s*locator<EventService>\(\),\s*['"]([\w.]+)['"]""", di)
    enum = without_comments(files.get("lib/domain/models/event_model/event_listener_model.dart", ""))
    names = re.search(r"enum Event\s*\{([^}]+)\}", enum)
    allowed = set(re.findall(r"\w+", names[1])) if names else set()
    owners = {
        "separar": ("controllers/separation_event_coordinator.dart", "_onRawSeparationEvent"),
        "carrinho.percurso.estagio": ("separation_items_viewmodel.dart", "_onCartEvent"),
    }
    if set(prefixes) != owners.keys():
        errors.append("socket_module.dart: confira os prefixos CRUD dos listeners")
    for prefix, (filename, handler) in owners.items():
        source = without_comments(files.get("lib/presentation/viewmodels/" + filename, ""))
        actions = set(re.findall(r"event:\s*Event\.(\w+),\s*callback:\s*" + handler + r"\b", source))
        if not actions <= allowed:
            errors.append(f"{filename}: ação ausente no enum Event")
        for action in actions:
            yield f"{prefix}.{action}.listen"


def dart_contracts(files, errors):
    channels, routes, guards = set(), set(), set()
    for path, source in files.items():
        if not path.startswith("lib/") or not path.endswith(".dart"):
            continue
        literals = {m["value"] for m in TOKENS.finditer(source) if m["quote"]}
        destination = guards if path.endswith(GUARDS) else channels
        destination.update(v for v in literals if re.fullmatch(CHANNEL, v))
        code = without_comments(source)
        if path.startswith("lib/data/"):
            routes.update(v for v in literals if v.startswith("X-Fila"))
            routes.update(http_calls(code, path, errors))

        if not any("$" in v and v.endswith((".listen", ".resolver")) for v in literals):
            continue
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
                channels.update(generic_listeners(files, errors))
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
    return channels, routes, guards - channels
