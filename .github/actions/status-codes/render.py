"""Writes STATUS_CODES.md's tables (and its retry timing) from status-codes.yaml (G3 P15 step 4), between its
`<!-- status-codes.yaml: <part> -->`
and `<!-- /status-codes.yaml -->` lines. Everything else in STATUS_CODES.md is written by hand.

Usage: render.py          rewrite STATUS_CODES.md
       render.py --check  fail if STATUS_CODES.md isn't what render.py would write (the "Status codes test" runs this)
"""
import os
import re
import sys

import yaml

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..")
BLOCK = re.compile(r"(<!-- status-codes\.yaml: (\w+) -->\n).*?(<!-- /status-codes\.yaml -->)", re.S)


def cell(value):
    return str(value if value is not None else "").replace("|", "\\|").replace("\n", " ")


def table(header, rows):
    lines = ["| " + " | ".join(header) + " |", "|" + "---|" * len(header)]
    lines += ["| " + " | ".join(cell(value) for value in row) + " |" for row in rows]
    return "\n".join(lines) + "\n"


def apps(row):
    return f"`{row['action']}`; retried first: `{row['retry']}`; outbox: `{row['outbox']}`"


def timing(rules):
    waits = [f"{ms / 1000:g} s" for ms in rules["retry_delays_ms"]]
    return (f"A request the apps send again by themselves waits {', '.join(waits[:-1])}, then {waits[-1]} before each new "
            f"try ({sum(rules['retry_delays_ms']) / 1000:g} s in all). A `Retry-After` of {rules['retry_after_max_s']} s "
            "or less replaces the wait; a longer one ends the tries.\n")


def tables(rules):
    legend = lambda title, part: table([title, "Means"], [[f"`{name}`", text] for name, text in rules[part].items()])
    return {
        "timing": timing(rules),
        "success": table(["Status", "Means", "Only when", "Example"],
                         [[r["status"], r["means"], r.get("only_when"), r.get("example")] for r in rules["success"]]),
        "errors": table(["Status", "Means", "Not for", "The apps", "The person sees", "Only when"],
                        [[r["status"], r["means"], r.get("not_for"), apps(r), r["sees"], r.get("only_when")]
                         for r in rules["errors"]]),
        "actions": legend("Action", "actions"),
        "retries": legend("Retried first", "retries"),
        "outbox": legend("Outbox", "outbox"),
        "words": table(["Status", "`error`", "Sent by", "The apps", "The person sees"],
                       [[r["status"], f"`{r['error']}`", r["sent_by"], apps(r), r["sees"]] for r in rules["words"]]),
        "refresh": table(["Status", "The apps", "The person sees"],
                         [[r["status"], f"`{r['action']}`", r["sees"]] for r in rules["refresh"]]),
        "sockets": table(["Close code", "Reason", "Means", "The apps"],
                         [[r["close"], f"`{r['reason']}`" if r.get("reason") else "any", r["means"], f"`{r['action']}`"]
                          for r in rules["sockets"]]),
    }


def render(text, rules):
    made = tables(rules)
    found = set()

    def fill(match):
        found.add(match.group(2))
        return match.group(1) + made[match.group(2)] + match.group(3)

    text = BLOCK.sub(fill, text)
    missing = set(made) - found
    if missing:
        raise SystemExit(f"STATUS_CODES.md has no place for: {', '.join(sorted(missing))}")
    return text


def main(args):
    with open(os.path.join(ROOT, "status-codes.yaml"), encoding="utf-8") as f:
        rules = yaml.safe_load(f)
    path = os.path.join(ROOT, "STATUS_CODES.md")
    with open(path, encoding="utf-8") as f:  # universal newlines, so a Windows checkout's CRLF compares equal
        before = f.read()
    after = render(before, rules)
    if "--check" in args:
        if after != before:
            print("STATUS_CODES.md's tables aren't what status-codes.yaml says: run "
                  "`python .github/actions/status-codes/render.py` and commit the result.")
            return 1
        print("STATUS_CODES.md matches status-codes.yaml")
        return 0
    with open(path, "w", encoding="utf-8") as f:
        f.write(after)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
