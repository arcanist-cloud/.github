"""Old names are marked, when a pull request deletes one (G3 P17 step 2).
Usage: deleted.py <pr contract> <base contract> <prod contract> [<names file>]

It fails when the pull request deletes a name that the contract prod runs still has, and the base branch doesn't mark
it as old. Names are compared route by route, after following every `$ref`, so renaming or moving a shared schema
deletes nothing. A name is a route, a query or header parameter, or a field of a request body or an answer (all
answers of a route together). Path parameters don't count: apps fill them in by position. A name inside a route or
field marked as old counts as marked. A name added after prod's version can be deleted freely.
The names file gets every deleted name, one per line ("name <name>" or "route <path>"), for the job to look up in
the other backends.
"""
import os
import re
import sys

import yaml

VERBS = {"get", "put", "post", "delete", "options", "head", "patch", "trace"}
DEPLOYS = "https://github.com/arcanist-cloud/.github/blob/main/DEPLOYS.md#marking-an-old-api-name"
DEPLOY_STATUS = "https://github.com/arcanist-cloud/helm-charts/issues/121"


def names(path):
    """{(route, place, name): (marked as old, route as written)}, e.g. (("GET", "/rooms/{}"), "answer", "items[].id")"""
    doc = yaml.safe_load(open(path, encoding="utf-8")) or {}
    out = {}

    def deref(n, seen):
        while isinstance(n, dict) and "$ref" in n:
            if n["$ref"] in seen:
                return None  # a schema that contains itself: its names are already counted
            seen = seen | {n["$ref"]}
            node = doc
            for part in n["$ref"][2:].split("/"):
                node = node[part.replace("~1", "/").replace("~0", "~")]
            n = node
        return n, seen

    def old(n, seen):
        return isinstance(n, dict) and (n.get("deprecated") is True or (deref(n, seen) or ({}, 0))[0].get("deprecated") is True)

    def fields(schema, route, place, prefix, inside_old, seen):
        found = deref(schema, seen)
        if not found or not isinstance(found[0], dict):
            return
        schema, seen = found
        inside_old = inside_old or schema.get("deprecated") is True
        for part in schema.get("allOf", []) + schema.get("oneOf", []) + schema.get("anyOf", []):
            fields(part, route, place, prefix, inside_old, seen)
        if "items" in schema:
            fields(schema["items"], route, place, prefix + "[]", inside_old, seen)
        for name, field in (schema.get("properties") or {}).items():
            full = f"{prefix}.{name}" if prefix else name
            marked = inside_old or old(field, seen)
            add(route, place, full, marked)
            fields(field, route, place, full, marked, seen)

    def add(route, place, name, marked):
        key = (route[0], route[1], place, name)
        out[key] = (out.get(key, (False,))[0] or marked, route[2])  # several answers: marked in one counts

    for written, item in (doc.get("paths") or {}).items():
        shared = item.get("parameters", [])
        for verb, op in item.items():
            if verb not in VERBS:
                continue
            route = (verb.upper(), re.sub(r"\{[^}]*\}", "{}", written), written)
            route_old = op.get("deprecated") is True
            add(route, "route", "", route_old)
            for p in shared + op.get("parameters", []):
                found = deref(p, frozenset())
                if found and found[0].get("in") in ("query", "header"):
                    add(route, found[0]["in"], found[0]["name"], route_old or old(p, frozenset()))
            for media in ((deref(op.get("requestBody") or {}, frozenset()) or ({},))[0].get("content") or {}).values():
                fields(media.get("schema"), route, "body", "", route_old, frozenset())
            for answer in (op.get("responses") or {}).values():
                for media in ((deref(answer, frozenset()) or ({},))[0].get("content") or {}).values():
                    fields(media.get("schema"), route, "answer", "", route_old, frozenset())
    return out


def parent(key):  # the name it sits in: a field's field or route, a parameter's route; None for a route
    verb, route, place, name = key
    if place == "route":
        return None
    head = name[:name.rfind(".")] if "." in name else ""
    while head.endswith("[]"):  # "items[].id" sits in "items"; "[].id" (a list answer) in the route
        head = head[:-2]
    return (verb, route, place, head) if head else (verb, route, "route", "")


def label(key, written):
    verb, _, place, name = key
    return f"{verb} {written}" if place == "route" else f"`{name}` ({verb} {written}, {place})"


pr, base, prod = (names(p) for p in sys.argv[1:4])
deleted = sorted(k for k in base if k not in pr)
unmarked = [k for k in deleted if k in prod and not base[k][0]]
unmarked_set = set(unmarked)
errors = [k for k in unmarked if parent(k) not in unmarked_set]  # a whole route or field, not each name in it

if len(sys.argv) > 4:
    deleted_set = set(deleted)
    lines = {}  # each name once, in order
    for k in deleted:
        if k[2] == "route":
            lines[f"route {base[k][1]}"] = None
        elif parent(k) not in deleted_set:
            lines["name " + re.split(r"\.|\[\]", k[3])[-1]] = None  # "items[].id" -> "id"
    with open(sys.argv[4], "w", encoding="utf-8") as f:
        f.writelines(line + "\n" for line in lines)

annotate = "::error title=Old names are marked::" if os.environ.get("GITHUB_ACTIONS") else ""
for k in errors:
    print(f"{annotate}{label(k, base[k][1])} is live in prod and was never marked as old. Mark it first, so the "
          f"Deploy status issue ({DEPLOY_STATUS}) can say when it's safe to delete.")
if errors:
    print(f"\n{len(errors)} deleted name(s) were never marked as old. How to mark one: {DEPLOYS}")
    sys.exit(1)
print(f"Deleted names: {len(deleted)}, all marked as old or newer than prod.")
