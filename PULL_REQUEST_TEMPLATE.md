## What and why

-

## Tests and Checks

Set up the two Claude skills once per computer: [REVIEWS.md](https://github.com/arcanist-cloud/.github/blob/main/REVIEWS.md).

⬜ still to do · ✅ done · $`\color{gray}\blacksquare`$ doesn't apply (copy it from here) · 🟦 GitHub Actions runs it: the live result is in the checks at the bottom of this PR, and nobody merges on red.

| ✓ | Check | How and when |
|---|---|---|
| ⬜ | **Tests written:** Each new or changed behaviour has a test that would fail if the behaviour broke. List the test files below, or say why none are needed (docs, comments or styling only).<br>In this PR, … | You or $`\color{orange}\textbf{Claude (AI)}`$ write the tests **while writing the branch**. |
| ⬜ | **Statuses and errors:** When the branch changes what an endpoint accepts or answers, its status codes and error messages must follow [STATUS_CODES.md](https://github.com/arcanist-cloud/.github/blob/main/STATUS_CODES.md), because the web and mobile apps decide what to show from them. The fields themselves are checked by machines: each backend's tests call its endpoints, using a throwaway test database where the backend has one, and compare every answer with its contract file (`openapi.yaml`, or `swagger.yaml` in api), and the apps build their types from each contract on `main`. No machine checks what a status or an error means, so it is checked here.<br>In this PR, … | You or $`\color{orange}\textbf{Claude (AI)}`$ check this **while writing the branch**. |
| ⬜ | **Safe mid-deploy:** During a deploy, old and new servers answer side by side for a few minutes, and people keep older app builds until they update. The change must work for all of them, for example by adding a new field before removing the old one, or the PR says why that's fine.<br>In this PR, … | You or $`\color{orange}\textbf{Claude (AI)}`$ check this **while writing the branch**. |
| ⬜ | **Code and test quality:** An AI review of the whole branch: every changed line plus the code it connects to, such as callers and tests, but not the rest of the app. It looks for bugs, security holes, missing tests and code that shouldn't exist, and every Must fix it finds is fixed.<br>In this PR, … | $`\color{orange}\textbf{Claude (AI)}`$ runs the [`/ponytail:ponytail-review`](https://github.com/DietrichGebert/ponytail) skill **prior to opening the PR**, and its verdict line goes under Review. |
| ⬜ | **Feature consistency:** An AI check that each feature the branch touches still matches its spec in feature-specs and, in web and mobile, its item in the app's feature map. If it says `Specs: needs update`, the spec PR merges first.<br>In this PR, … | $`\color{orange}\textbf{Claude (AI)}`$ runs the [`/spec-review`](https://github.com/arcanist-cloud/feature-specs/blob/main/skills/spec-review/SKILL.md) skill **prior to opening the PR**, and its verdict line goes under Review. |
| 🟦 | **Tests pass:** The repo's whole test suite runs. Web also typechecks and lints, and backends with a contract also check every test answer against it.<br>In this PR, … | $`\color{purple}\textbf{GitHub Actions (Non-AI)}`$ runs the repo's tests on every push, and they must be green **prior to merging the PR**. |
| 🟦 | **Apps still compile:** When a backend PR changes its contract file, web and mobile are typechecked against the new contract, so a field the apps read can't disappear unnoticed. Other PRs skip it.<br>In this PR, … | $`\color{purple}\textbf{GitHub Actions (Non-AI)}`$ runs "Frontends still compile" on every push that changes the contract, and it must be green **prior to merging the PR**. |
| 🟦 | **Feature map:** In web and mobile, every item in the app's feature map has a test tagged with its id, or a reason it has none.<br>In this PR, … | $`\color{purple}\textbf{GitHub Actions (Non-AI)}`$ runs "Feature map" on every push, and it must be green **prior to merging the PR**. |

Test files added or changed:

-

## Review

<!-- Each review's verdict line, e.g.
ponytail-review 3f2a1c0: Ship. Fixed 1 (double send). Skipped 4: rename, out of scope.
spec-review 3f2a1c0: Specs: in sync.
-->
