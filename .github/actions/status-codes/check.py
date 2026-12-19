"""Fails a contract that lists a status status-codes.yaml doesn't, a 2xx that answers `success: false`, or a route whose
only error entry is `default` (G3 P15). With --base, also reports what each status the contract adds or describes
differently does to the apps (P15 step 4), into $GITHUB_STEP_SUMMARY when it's set.

The statuses come from status-codes.yaml, so a new one is added there first (STATUS_CODES.md, "Changing this file").
Reads OpenAPI 3 (`content`) and Swagger 2 (`schema`, api).
Usage: check.py <contract> [--base <the same contract before the change>] [--rules <status-codes.yaml>]
A --base file that doesn't exist or is empty counts as a contract with no routes (a new backend).
"""
import argparse
import os
import sys

import yaml

RULES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "status-codes.yaml")


def resolve(doc, node):
    for _ in range(10):
        if not (isinstance(node, dict) and "$ref" in node):
            break
        target = doc
        for part in node["$ref"].lstrip("#/").split("/"):
            target = target.get(part, {}) if isinstance(target, dict) else {}
        node = target
    return node if isinstance(node, dict) else {}


def answers_success_false(doc, response):
    schemas = [media.get("schema", {}) for media in (response.get("content") or {}).values()]
    schemas.append(response.get("schema", {}))
    for schema in schemas:
        success = resolve(doc, resolve(doc, schema).get("properties", {}).get("success", {}))
        if success.get("enum") == [False]:
            return True
    return False


def responses(doc):
    """{(route, status): description} for every listed status, `default` and ranges included."""
    found = {}
    for path, operations in ((doc or {}).get("paths") or {}).items():
        for method, operation in (operations or {}).items():
            if isinstance(operation, dict) and "responses" in operation:
                for status, response in operation["responses"].items():
                    found[(f"{method.upper()} {path}", str(status))] = resolve(doc, response).get("description", "")
    return found


def load(path):
    if not path or not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8-sig") as f:
        return yaml.safe_load(f) or {}


def problems_in(doc, allowed):
    problems = []
    for path, operations in (doc.get("paths") or {}).items():
        for method, operation in (operations or {}).items():
            if not isinstance(operation, dict) or "responses" not in operation:
                continue
            where = f"{method.upper()} {path}"
            statuses = [str(status) for status in operation["responses"]]
            if "default" in statuses and not any(status[0] in "45" for status in statuses):
                problems.append(f"{where} lists its errors only as `default`, so the tests let any status through: list "
                                "each status it sends instead (STATUS_CODES.md, \"Changing this file\").")
            for status, response in operation["responses"].items():
                if not str(status).isdigit():  # `default`, or a range such as 5XX
                    continue
                if int(status) not in allowed:
                    problems.append(f"{where} lists {status}, which status-codes.yaml doesn't have: add it there first "
                                    '(STATUS_CODES.md, "Changing this file"), or use the status it gives for this meaning.')
                elif 200 <= int(status) < 300 and answers_success_false(doc, resolve(doc, response)):
                    problems.append(f"{where} answers {status} with success: false. An error is a 4xx or 5xx "
                                    '(STATUS_CODES.md, "Never 200 with an error inside").')
    return problems


def report(doc, base, rows):
    """A Markdown table: each status the contract adds to a route, or describes differently, and what it does."""
    before = responses(base)
    # Statuses only, and only those the yaml has: an unknown one is already a problem
    changed = [(key, text) for key, text in responses(doc).items()
               if before.get(key) != text and key[1].isdigit() and int(key[1]) in rows]
    if not changed:
        return "No route adds a status or describes one differently, so nothing changes for the apps.\n"
    flat = lambda text: " ".join(str(text or "").split()).replace("|", "\\|")
    lines = ["What each status this change adds or describes differently does (status-codes.yaml). Check each "
             '"only when" against the code:', "",
             "| Route | Status | The contract says | The apps | The person sees | Only when |", "|---|---|---|---|---|---|"]
    for (route, status), text in sorted(changed):
        row = rows[int(status)]
        apps = f"`{row['action']}`; retried first: `{row['retry']}`; outbox: `{row['outbox']}`" if "action" in row else "success"
        what = "added" if (route, status) not in before else "described differently"
        lines.append(f"| `{route}` | {status} ({what}) | {flat(text)} | {apps} | {flat(row.get('sees', row.get('means')))} "
                     f"| {flat(row.get('only_when')) or '—'} |")
    return "\n".join(lines) + "\n"


def main(argv):
    sys.stdout.reconfigure(encoding="utf-8")  # contracts quote emoji; Windows' console would refuse them
    parser = argparse.ArgumentParser()
    parser.add_argument("contract")
    parser.add_argument("--base")
    parser.add_argument("--rules", default=RULES)
    args = parser.parse_args(argv)
    with open(args.rules, encoding="utf-8") as f:
        rules = yaml.safe_load(f)
    rows = {row["status"]: row for row in rules["success"] + rules["errors"] if isinstance(row["status"], int)}
    with open(args.contract, encoding="utf-8-sig") as f:  # a missing contract is an error, unlike a missing --base
        doc = yaml.safe_load(f)
    problems = problems_in(doc, rows)
    for problem in problems:
        print(problem)
    if args.base is not None:
        text = report(doc, load(args.base), rows)
        print(text)
        if os.environ.get("GITHUB_STEP_SUMMARY"):
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as f:
                f.write(f"### Statuses in {args.contract}\n\n{text}")
    if problems:
        return 1
    print(f"Statuses are in status-codes.yaml in {args.contract}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
