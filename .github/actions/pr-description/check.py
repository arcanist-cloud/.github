"""Fails a pull request whose description still has the PR template's Tests and Checks table unfilled, or no review
verdict lines (REVIEWS.md). It fails on:

- a table row with no mark, or marked ❌ ("still to do");
- a row whose "In this PR, …" was never replaced;
- no table at all (the template wasn't used);
- no `ponytail-review <commit>:` line, or no `spec-review <commit>:` line.

Text inside <!-- --> doesn't count: the template's example verdict lines (`ponytail-review 3f2a1c0: …`) sit there.
Works on the org's template and on web's own, whose headings differ: it finds the table by its rows,
`| ✅ | **Tests written:** …`.

Usage: check.py <file with the description>. The action passes the pull request's body from the event.
"""
import os
import re
import sys

MARKS = {"✅", "⬛", "🟦"}  # done, doesn't apply, GitHub Actions runs it
ROW = re.compile(r"^\|\s*(\S*)\s*\|\s*\*\*([^*]+?):\*\*(.*)$", re.MULTILINE)
REVIEW = r"^\s*{}-review [0-9a-f]{{7,40}}:"


def problems(description):
    text = re.sub(r"<!--.*?-->", "", description, flags=re.DOTALL)
    rows = ROW.findall(text)
    if not rows:
        return ["The Tests and Checks table is missing: start the description from the repo's PR template."]

    found = []
    for mark, check, rest in rows:
        mark = mark.replace("️", "")  # an emoji typed or pasted often carries this invisible variation selector
        if "In this PR, …" in rest:
            found.append(f"{check}: replace the \"…\" after \"In this PR,\" with what this PR did, or why the row doesn't apply.")
        if mark == "❌":
            found.append(f"{check}: marked ❌, still to do.")
        elif mark not in MARKS:
            found.append(f"{check}: needs a mark, ✅ done, ⬛ doesn't apply, or 🟦 GitHub Actions runs it.")
    for review in ("ponytail", "spec"):
        if not re.search(REVIEW.format(review), text, re.MULTILINE):
            found.append(f"Review: no `{review}-review <commit>: …` verdict line (REVIEWS.md).")
    return found


def main():
    with open(sys.argv[1], encoding="utf-8") as file:
        found = problems(file.read())
    report = "\n".join(f"- {p}" for p in found) or "The Tests and Checks table and both review verdicts are filled in."
    print(report)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write(f"### PR description\n\n{report}\n")
    sys.exit(1 if found else 0)


if __name__ == "__main__":
    main()
