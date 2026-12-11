"""Old names are marked (G3 P17): check one contract's marks for old API names. Usage: check.py <contract.yaml>

It fails when
1. something is `deprecated: true` without `x-replaced-by`;
2. `x-replaced-by` names something that isn't in the same place (the same route's parameters, the same object's
   fields, or the same method on another path), or that is marked as old itself;
3. a description says "old name" or "older builds", and names nothing there that is marked as old: not itself, the
   names beside it, its own fields, nor (for a route) its parameters and body fields. "Filter by attribute_id (old
   name: trait_id)" passes only with a marked `trait_id` beside `attribute_id`.
How to mark an old name: DEPLOYS.md, "Marking an old API name".
"""
import os
import re
import sys

import yaml

OLD_WORDS = re.compile(r"\bold name\b|\bolder builds\b", re.I)  # only these two: wider words match ordinary sentences
VERBS = {"get", "put", "post", "delete", "options", "head", "patch", "trace"}
DEPLOYS = "https://github.com/arcanist-cloud/.github/blob/main/DEPLOYS.md#marking-an-old-api-name"

contract = sys.argv[1]
doc = yaml.safe_load(open(contract, encoding="utf-8"))
errors = []


def deref(n):
    while isinstance(n, dict) and "$ref" in n:
        node = doc
        for part in n["$ref"][2:].split("/"):
            node = node[part.replace("~1", "/").replace("~0", "~")]
        n = node
    return n


def old(n):
    return isinstance(n, dict) and (n.get("deprecated") is True or deref(n).get("deprecated") is True)


def where(path):  # ["paths", "/x", "get", "requestBody", ...] -> "POST /x > requestBody > ..."
    if path[:1] == ["paths"] and len(path) > 2 and path[2] in VERBS:
        head, rest = f"{path[2].upper()} {path[1]}", path[3:]
    else:
        head, rest = "/".join(path[:3]), path[3:]
    if len(rest) == 2 and rest[0] == "parameters":  # a parameter: its name says which
        rest = []
    return " > ".join([head] + [p for p in rest if p not in ("properties", "content", "application/json", "schema")])


def check_replacement(name, at, new, candidates, place):
    if new is None:
        return
    if new not in candidates:
        errors.append(f"`{name}` ({at}) says it's replaced by `{new}`, but there's no `{new}` {place}. "
                      "Name the replacement as the contract spells it.")
    elif old(candidates[new]):
        errors.append(f"`{name}` ({at}) says it's replaced by `{new}`, but `{new}` is marked as old too. "
                      "Name the one new code should use.")


# Rule 2 for routes and their parameters
replaced_routes = set()
for route, item in (doc.get("paths") or {}).items():
    shared = [deref(p) for p in item.get("parameters", [])]
    for verb, op in item.items():
        if verb not in VERBS:
            continue
        at = f"{verb.upper()} {route}"
        if op.get("deprecated") is True and op.get("x-replaced-by"):
            new = op["x-replaced-by"]
            replaced_routes.add((verb, new))
            others = {p: doc["paths"][p][verb] for p in doc["paths"] if verb in doc["paths"][p]}
            check_replacement(at, at, new, others, f"route with {verb.upper()}")
        params = {p["name"]: p for p in shared + [deref(p) for p in op.get("parameters", [])]}
        for name, p in params.items():
            if p.get("deprecated") is True:
                check_replacement(name, at, p.get("x-replaced-by"), params, "among its parameters")


def old_words(node):
    return " ".join(node[k] for k in ("description", "summary") if isinstance(node.get(k), str) and OLD_WORDS.search(node[k]))


def fields_of(schema):
    schema = deref(schema)
    return schema.get("properties") if isinstance(schema, dict) and isinstance(schema.get("properties"), dict) else {}


def route_names(route, op):  # a route's parameters and top-level body fields, by name
    names = {p["name"]: p for p in map(deref, doc["paths"][route].get("parameters", []) + op.get("parameters", []))}
    for media in (deref(op.get("requestBody")) or {}).get("content", {}).values():
        names.update(fields_of(media.get("schema")))
    return names


# Rules 1 and 3 everywhere, and rule 2 for fields. `beside` holds the names beside this one, by name: the same object's
# fields, or the same route's parameters.
def walk(node, path, inside_old=False, beside=None):
    if isinstance(node, list):
        for i, v in enumerate(node):
            walk(v, path + [str(i)], inside_old, beside)
        return
    if not isinstance(node, dict):
        return
    is_route = len(path) > 2 and path[-3] == "paths" and path[-1] in VERBS
    name = f"{path[-1].upper()} {path[-2]}" if is_route else node.get("name") or (path[-1] if path else "")
    at = where(path)
    label = at if name == "schema" else f"`{name}` ({at})"
    if node.get("deprecated") is True and "x-replaced-by" not in node:
        errors.append(f"{label} is marked as old, but not what replaces it. "
                      "Add `x-replaced-by: <new name>`, or `null` if nothing does.")
    fields = fields_of(node) if "properties" in node else {}
    text = old_words(node)
    if text and not (inside_old or old(node) or (is_route and (path[-1], path[-2]) in replaced_routes)):
        here = {**(beside or {}), **fields, **(route_names(path[-2], node) if is_route else {})}
        named = {t.rstrip(".") for t in re.findall(r"[\w/{}\[\].-]+", text)}
        if not any(old(n) for k, n in here.items() if k in named):
            errors.append(f"The description of {label} calls a name old, but names nothing there that is marked as "
                          "old. Add the old name beside the new one, with `deprecated: true` and `x-replaced-by`.")
    inside_old = inside_old or node.get("deprecated") is True
    for key, value in node.items():
        if key == "properties" and fields:
            for field, f in fields.items():
                if isinstance(f, dict) and f.get("deprecated") is True:
                    check_replacement(field, where(path + [key, field]), f.get("x-replaced-by"), fields, "beside it")
                walk(f, path + [key, field], inside_old, fields)
        elif key == "parameters" and isinstance(value, list):
            params = route_names(path[-2], node) if is_route else {deref(p).get("name"): deref(p) for p in value}
            walk(value, path + [key], inside_old, params)
        else:
            walk(value, path + [key], inside_old)


walk(doc, [])
errors = list(dict.fromkeys(errors))  # a shared $ref'd schema is reached once per route that uses it
annotate = "::error title=Old names are marked::" if os.environ.get("GITHUB_ACTIONS") else ""
for e in errors:
    print(annotate + e)
if errors:
    print(f"\n{len(errors)} problem(s) with old names in {contract}. How to mark one: {DEPLOYS}")
    sys.exit(1)
print(f"Old names are marked in {contract}.")
