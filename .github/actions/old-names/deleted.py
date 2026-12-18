"""Old names are marked, when a pull request deletes one (G3 P17 step 2), and no app in use still uses it (G3 P12).
Usage: deleted.py <pr contract> <base contract> <prod contract> [<names file> [<service> [<issue body file>]]]

It fails when the pull request deletes a name that the contract prod runs still has, and the base branch doesn't mark
it as old. Names are compared route by route, after following every `$ref`, so renaming or moving a shared schema
deletes nothing. A name is a route, a query or header parameter, or a field of a request body or an answer (all
answers of a route together). Path parameters don't count: apps fill them in by position. A name inside a route or
field marked as old counts as marked. A name added after prod's version can be deleted freely.
The names file gets every deleted name, one per line ("name <name>" or "route <path>"), for the job to look up in
the other backends.
With <service>, it also fails when a marked name prod still has is used by an allowed iOS version or web prod, as the
pinned Deploy status issue in helm-charts says (its "Deprecated Names and Fields" table: every allowed app compiled
against the contracts without their old names, by helm-charts' scripts/deploy-status/usage.mjs). The issue is read
from GitHub with GH_TOKEN, only when there's such a name; tests pass its body as a file.
"""
import base64
import gzip
import json
import os
import re
import sys
import urllib.error
import urllib.request

import yaml

VERBS = {"get", "put", "post", "delete", "options", "head", "patch", "trace"}
DEPLOYS = "https://github.com/arcanist-cloud/.github/blob/main/DEPLOYS.md#marking-an-old-api-name"
DEPLOY_STATUS = "https://github.com/arcanist-cloud/helm-charts/issues/121"


def names(path):
    """{(route, place, name): (marked as old, route as written, what its own marks say replaces it)}, e.g.
    (("GET", "/rooms/{}"), "answer", "items[].id"). The replacements are the Deploy status table's `current` (None for
    `x-replaced-by: null`, a route's with its method); empty when only a route or field it sits in is marked."""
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

    def replacement(n, seen):  # read as helm-charts' deprecatedNames reads it: from the schema a $ref leads to
        return (deref(n, seen) or ({}, 0))[0].get("x-replaced-by")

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
            own = old(field, seen)
            add(route, place, full, inside_old or own, [replacement(field, seen)] if own else [])
            fields(field, route, place, full, inside_old or own, seen)

    def add(route, place, name, marked, replaced=()):
        key = (route[0], route[1], place, name)
        was = out.get(key, (False, None, frozenset()))
        out[key] = (was[0] or marked, route[2], was[2] | set(replaced))  # several answers: marked in one counts

    for written, item in (doc.get("paths") or {}).items():
        shared = item.get("parameters", [])
        for verb, op in item.items():
            if verb not in VERBS:
                continue
            route = (verb.upper(), re.sub(r"\{[^}]*\}", "{}", written), written)
            route_old = op.get("deprecated") is True
            to = op.get("x-replaced-by")
            add(route, "route", "", route_old, [f"{verb.upper()} {to}" if to else None] if route_old else [])
            for p in shared + op.get("parameters", []):
                found = deref(p, frozenset())
                if found and found[0].get("in") in ("query", "header"):
                    own = old(p, frozenset())
                    add(route, found[0]["in"], found[0]["name"], route_old or own, [replacement(p, frozenset())] if own else [])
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


def leaf(name):  # "items[].id" -> "id"
    return re.split(r"\.|\[\]", name)[-1]


def row_names(key, written):
    """The Deploy status table's names for a name, each with the key it's for: its own, then those of the fields and
    route it sits in, whose rows cover it when it isn't marked itself. A route is "GET /rooms/{room_id}"; anything else
    its own name, which other old names of the same backend can share (in_use tells them apart by replacement)."""
    while key:
        yield (f"{key[0]} {written}" if key[2] == "route" else leaf(key[3])), key
        key = parent(key)


def annotation(title):
    return f"::error title={title}::" if os.environ.get("GITHUB_ACTIONS") else ""


def stop(message):
    print(annotation("Apps in use") + message)
    sys.exit(1)


def status_data(body_file):
    """The data hidden in the Deploy status issue (helm-charts' render-issue.mjs, dataComment), or a stop."""
    if body_file:
        body = open(body_file, encoding="utf-8").read()
    else:
        request = urllib.request.Request(
            "https://api.github.com/repos/arcanist-cloud/helm-charts/issues?labels=deploy-status&state=open&per_page=1",
            headers={"Authorization": f"Bearer {os.environ['GH_TOKEN']}", "Accept": "application/vnd.github+json",
                     "X-GitHub-Api-Version": "2022-11-28"})
        try:
            with urllib.request.urlopen(request, timeout=30) as answer:
                issues = json.load(answer)
        except urllib.error.HTTPError as e:
            hint = ' The "Arcanist CI Read" App needs "Issues: Read-only".' if e.code in (403, 404) else ""
            stop(f"GitHub answered {e.code} when asked for the Deploy status issue.{hint}")
        except urllib.error.URLError as e:
            stop(f"Couldn't reach GitHub for the Deploy status issue: {e.reason}.")
        if not issues:
            stop("helm-charts has no open Deploy status issue, so nobody knows which apps use the deleted names.")
        body = issues[0].get("body") or ""
    m = re.search(r"<!-- deploy-status-data:v(\d+) ([A-Za-z0-9+/=]+) -->", body)
    if not m:
        stop(f"The Deploy status issue ({DEPLOY_STATUS}) has no status data in it.")
    if m.group(1) != "1":
        stop("The Deploy status issue's data is a newer version than this check understands. Update deleted.py.")
    return json.loads(gzip.decompress(base64.b64decode(m.group(2))))


def in_use(keys, service, body_file):
    """Prints each name an allowed app still uses, or that the Deploy status table doesn't list; True if any."""
    data = status_data(body_file)
    rows = {}
    for r in data["deprecated"]:
        if r["repo"] == service:
            rows.setdefault(r["old"], []).append(r)
    found = False
    for k in keys:
        written = base[k][1]
        listed = {}  # each table name once, with the key it was found for
        for n, key in row_names(k, written):
            if n in rows:
                listed.setdefault(n, key)
        if not listed:
            found = True
            print(f"{annotation('Apps in use')}{label(k, written)} isn't in the Deploy status issue's Deprecated Names "
                  f"table (accurate as of {data['updatedText']}), so it isn't known whether an app uses it. The table "
                  f"lists a name once {service}'s main marks it as old and the issue refreshes after the next deploy; "
                  f"then run this check again.")
            continue
        own = next(row_names(k, written))[0]
        for name, key in listed.items():
            # Same spelling, other rows: chat's query `page` (→ next_page_token) isn't its answer's (→ nextPageToken).
            # The rows whose replacement is this place's; none of them matching, all of them, to be safe.
            replaced = base[key][2] if key in base else frozenset()
            for r in [r for r in rows[name] if r["current"] in replaced] or rows[name]:
                if not r["deleteNow"]:
                    found = True
                    via = "" if name == own else f" (the table's row for `{name}`)"
                    print(f"{annotation('Apps in use')}{label(k, written)} is still used by {r['usedInText']}{via}, so "
                          f"it can't be deleted yet. Deploy status ({DEPLOY_STATUS}) says \"Delete When Min Version Is: "
                          f"{r['deleteWhen']}\".")
    if not found:
        print(f"No allowed app uses the deleted names (Deploy status, accurate as of {data['updatedText']}).")
    return found


pr, base, prod = (names(p) for p in sys.argv[1:4])
deleted = sorted(k for k in base if k not in pr)
deleted_set = set(deleted)
unmarked = [k for k in deleted if k in prod and not base[k][0]]
unmarked_set = set(unmarked)
errors = [k for k in unmarked if parent(k) not in unmarked_set]  # a whole route or field, not each name in it

if len(sys.argv) > 4:
    lines = {}  # each name once, in order
    for k in deleted:
        if k[2] == "route":
            lines[f"route {base[k][1]}"] = None
        elif parent(k) not in deleted_set:
            lines["name " + leaf(k[3])] = None
    with open(sys.argv[4], "w", encoding="utf-8") as f:
        f.writelines(line + "\n" for line in lines)

for k in errors:
    print(f"{annotation('Old names are marked')}{label(k, base[k][1])} is live in prod and was never marked as old. "
          f"Mark it first, so the Deploy status issue ({DEPLOY_STATUS}) can say when it's safe to delete.")
if errors:
    print(f"\n{len(errors)} deleted name(s) were never marked as old. How to mark one: {DEPLOYS}")

# The marked names prod still serves, each whole route or field once: an allowed app may still use them.
served = [k for k in deleted if k in prod and base[k][0] and parent(k) not in deleted_set]
used = len(sys.argv) > 5 and bool(served) and in_use(served, sys.argv[5], sys.argv[6] if len(sys.argv) > 6 else None)
if errors or used:
    sys.exit(1)
print(f"Deleted names: {len(deleted)}, all marked as old or newer than prod.")
