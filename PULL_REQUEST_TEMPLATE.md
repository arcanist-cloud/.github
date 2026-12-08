## What and why

-

## Tests and Checks

Set up the two Claude skills once per computer: [REVIEWS.md](https://github.com/arcanist-cloud/.github/blob/main/REVIEWS.md). Change ⬜ to ✅ when done; a row that doesn't apply gets ✅ n/a.

| ✓ | Check | How and when |
|---|---|---|
| ⬜ | **Tests written:** every behaviour change has a test (files listed below), or the PR says why none apply (docs, comments or styling only). | By you or your Claude, before opening the PR |
| ⬜ | **Code and test quality:** checked the whole branch, meaning every changed line and the code it connects to (callers, tests), not the rest of the app. Every Must fix fixed. | Claude skill [`/ponytail:ponytail-review`](https://github.com/DietrichGebert/ponytail) (AI), before opening the PR. Verdict under Review. |
| ⬜ | **Feature consistency:** compared each feature the branch touches against its feature specs and, in web and mobile, its feature-map items. If it says `Specs: needs update`, the spec PR merged first. | Claude skill [`/spec-review`](https://github.com/arcanist-cloud/feature-specs/blob/main/skills/spec-review/SKILL.md) (AI), before opening the PR. Verdict under Review. |
| ⬜ | **Statuses and errors:** if a response or request changed, its statuses and errors follow [STATUS_CODES.md](https://github.com/arcanist-cloud/.github/blob/main/STATUS_CODES.md). | By you or your Claude, before opening the PR |
| ⬜ | **Safe mid-deploy:** works while old pods still serve and older app builds are still installed, or the PR says why it's fine. | By you or your Claude, before opening the PR |
| ⬜ | **Tests pass:** the repo's whole test suite. Web: typecheck, lint, Jest, Playwright. Backends with a contract also check every test response against it. | The repo's test run in GitHub Actions (non-AI), on every push. Green before merging. |
| ⬜ | **Apps still compile** (backend PRs that change the contract file): web and mobile typecheck against the new contract. | "Frontends still compile" in GitHub Actions (non-AI), on every push. Green before merging. |
| ⬜ | **Feature map** (web, mobile): every map item has a tagged test or a skip reason. | "Feature map" in GitHub Actions (non-AI), on every push. Green before merging. |

Test files added or changed:

-

## Review

<!-- Each review's verdict line, e.g.
ponytail-review 3f2a1c0: Ship. Fixed 1 (double send). Skipped 4: rename, out of scope.
spec-review 3f2a1c0: Specs: in sync.
-->
