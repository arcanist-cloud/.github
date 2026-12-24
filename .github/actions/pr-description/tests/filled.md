## What and why

**For users:** Nothing users can see.

## Tests and Checks

| ✓ | Check | How and when |
|---|---|---|
| ✅ | **Tests written:** Each new or changed behaviour has a test.<br><br>In this PR, `test/rooms.test.ts` covers the new limit. | You write them. |
| ⬛️ | **Feature map:** In web and mobile, every item has a test.<br><br>In this PR, nothing: this is a backend. | GitHub Actions. |
| 🟦 | **Tests pass:** The repo's whole test suite runs.<br><br>In this PR, the suite runs on every push. | GitHub Actions. |

## Review

<!-- Each review's verdict line, e.g.
ponytail-review 3f2a1c0: Ship.
-->
ponytail-review 9b1e2d4: Ship. Fixed 1 (double send).
spec-review 9b1e2d4: Specs: in sync. Old API names: none.
