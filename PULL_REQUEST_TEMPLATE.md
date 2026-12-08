## What and why

-

## Tests and Checks

Set up the two Claude skills once per computer: [REVIEWS.md](https://github.com/arcanist-cloud/.github/blob/main/REVIEWS.md).

⬜ still to do · ✅ done · ➖ doesn't apply · 🟦 GitHub Actions runs it: the live result is in the checks at the bottom of this PR, and nobody merges on red.

| ✓ | Check | How and when |
|---|---|---|
| ⬜ | **Tests written.** Each new or changed behaviour has a test that would fail if it broke. List the test files below, or say why none apply (docs, comments or styling only). | Written by you or your Claude, while making the change. |
| ⬜ | **Statuses and errors.** If the PR changes what an endpoint accepts or answers, its status codes and error messages follow [STATUS_CODES.md](https://github.com/arcanist-cloud/.github/blob/main/STATUS_CODES.md), so the apps show the right thing. | Checked by you or your Claude, while making the change. |
| ⬜ | **Safe mid-deploy.** The change still works while old servers are serving and people are on older app builds, or the PR says why that's fine. | Checked by you or your Claude, while making the change. |
| ⬜ | **Code and test quality.** An AI review of the whole branch: every changed line and the code it connects to (callers, tests), but not the rest of the app. It looks for bugs, security holes, missing tests and code that shouldn't exist. Every Must fix is fixed. | Claude skill [`/ponytail:ponytail-review`](https://github.com/DietrichGebert/ponytail) (AI), before opening the PR. Verdict line under Review. |
| ⬜ | **Feature consistency.** An AI check that each feature the branch touches still matches its feature spec and, in web and mobile, its feature-map item. If it says `Specs: needs update`, the spec PR merges first. | Claude skill [`/spec-review`](https://github.com/arcanist-cloud/feature-specs/blob/main/skills/spec-review/SKILL.md) (AI), before opening the PR. Verdict line under Review. |
| 🟦 | **Tests pass.** The repo's whole test suite runs. Web also typechecks and lints; backends with a contract also check every test response against it. | GitHub Actions (non-AI), on every push. |
| 🟦 | **Apps still compile.** For backend PRs that change the contract file: web and mobile are typechecked against the new contract, so a field the apps read can't disappear unnoticed. | "Frontends still compile" in GitHub Actions (non-AI), on every push. |
| 🟦 | **Feature map.** In web and mobile: every item in the feature map has a tagged test, or a reason it has none. | "Feature map" in GitHub Actions (non-AI), on every push. |

Test files added or changed:

-

## Review

<!-- Each review's verdict line, e.g.
ponytail-review 3f2a1c0: Ship. Fixed 1 (double send). Skipped 4: rename, out of scope.
spec-review 3f2a1c0: Specs: in sync.
-->
