# Arcanist PR rules (arcanist-cloud/.github AGENT_RULES.md)

- Before opening a PR in an arcanist-cloud repo, run /ponytail:ponytail-review and /spec-review on the whole branch (`origin/<default branch>...HEAD`: `dev` in arcanist-fullstack, `main` elsewhere) and fix every Must fix. Give each Should fix you skip a one-line reason in the PR's Review section. After a non-trivial fix, run the review again on the new commit. A `Specs: needs update` verdict means the spec PR in feature-specs merges first.
- Start the PR description from the repo's PR template: its own `.github/PULL_REQUEST_TEMPLATE.md`, else the org's in arcanist-cloud/.github. `gh pr create --body-file` skips GitHub's template, so copy it in. Fill in every row of its Tests and Checks table as the comment above the table says (a mark, and full sentences after "In this PR,"), and put both reviews' verdict lines in its Review section. Leave no second, unfilled copy of the template in the description.
- When the reviews say `Verdict: Ship.`, push the branch, open the PR and give its link.
- Merge only when every check on the PR has finished green, "PR description is filled in" included. GitHub can't enforce this on our plan, so it's on whoever merges. Merging on red needs a written reason in the PR.
- Names say plainly what they hold (`blockchainEnabled`, not `enabled`), and comments say why the code does what it does.
