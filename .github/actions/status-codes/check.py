"""Fails a contract that lists a status STATUS_CODES.md doesn't, a 2xx that answers `success: false`, or a route whose
only error entry is `default` (G3 P15).

The statuses come from STATUS_CODES.md's own tables, so a new one is added there first ("Changing this file").
Reads OpenAPI 3 (`content`) and Swagger 2 (`schema`, api). Usage: check.py <contract> [<STATUS_CODES.md>]
"""
import os
import re
import sys

import yaml

RULEBOOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "STATUS_CODES.md")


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


def main(contract, rulebook=RULEBOOK):
    with open(rulebook, encoding="utf-8") as f:
        allowed = {int(code) for code in re.findall(r"^\| (\d{3}) \|", f.read(), re.M)}
    with open(contract, encoding="utf-8-sig") as f:
        doc = yaml.safe_load(f)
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
                    problems.append(f"{where} lists {status}, which STATUS_CODES.md doesn't have: add it there first "
                                    '(its "Changing this file"), or use the status it gives for this meaning.')
                elif 200 <= int(status) < 300 and answers_success_false(doc, resolve(doc, response)):
                    problems.append(f"{where} answers {status} with success: false. An error is a 4xx or 5xx "
                                    '(STATUS_CODES.md, "Never 200 with an error inside").')
    for problem in problems:
        print(problem)
    if problems:
        return 1
    print(f"Statuses are in STATUS_CODES.md in {contract}")
    return 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
