## What and why

-

## Checks

Setting up the two reviews, or not on Claude Code: [REVIEWS.md](https://github.com/arcanist-cloud/.github/blob/main/REVIEWS.md).

- [ ] Reviewed the whole branch with [`/ponytail:ponytail-review`](https://github.com/DietrichGebert/ponytail) and fixed every Must fix (verdict below).
- [ ] Checked the whole branch against the feature specs with [`/spec-review`](https://github.com/arcanist-cloud/feature-specs/blob/main/skills/spec-review/SKILL.md); if it says `Specs: needs update`, the spec PR merged first (verdict below).
- [ ] If it changes a response or request: the hooks in `arcanist-fullstack` and `arcanist-mobile` match, and its statuses and errors follow [STATUS_CODES.md](https://github.com/arcanist-cloud/.github/blob/main/STATUS_CODES.md).
- [ ] Safe while production is mid-deploy (old pods still serving, older app builds still installed), or the PR says why it's fine.

## Review

<!-- Each review's verdict line, e.g.
ponytail-review 3f2a1c0: Ship. Fixed 1 (double send). Skipped 4: rename, out of scope.
spec-review 3f2a1c0: Specs: in sync.
-->
