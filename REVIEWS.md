# PR reviews

Before a PR in any Arcanist repo is ready, its author's AI agent runs two reviews on the whole branch, and the PR's
**Review** section gets each one's verdict line.

| Review | Checks | Verdict line, for example |
|---|---|---|
| `ponytail-review` | The code: bugs, security, load, tests, code that shouldn't exist. | `ponytail-review 3f2a1c0: Ship. Fixed 1 (double send).` |
| `spec-review` | The change against the [feature specs](https://github.com/arcanist-cloud/feature-specs) and, in web and mobile, the app's feature map. In a backend, also that every API name the branch makes old is [marked as old](DEPLOYS.md#marking-an-old-api-name). | `spec-review 3f2a1c0: Specs: in sync.` In a backend: `spec-review 3f2a1c0: Specs: in sync. Old API names: none.` |

Run both on the same range: `origin/<default branch>...HEAD` (`dev` for arcanist-fullstack, `main` for the rest).
Fix every Must fix. A `Specs: needs update` verdict means the spec PR in feature-specs merges first.
`Old API names: not marked` means the branch marks them before its PR opens.

Set each one up once per computer.

## ponytail-review

In Claude Code:

```
/plugin marketplace add DietrichGebert/ponytail
/plugin install ponytail@ponytail
```

Then run `/ponytail:ponytail-review` on the branch. The plugin also turns on "ponytail mode" (lean code) in every
session; `/ponytail lite` softens it, and "stop ponytail" turns it off for that session.

**Other agents:** give yours ponytail's
[review instructions](https://github.com/DietrichGebert/ponytail/blob/main/skills/ponytail-review/SKILL.md).

## spec-review

The skill lives in `feature-specs` (a private repo: you need access to arcanist-cloud). Link it rather than copy it,
so `git pull` keeps it current and it finds the specs next to itself.

1. Clone `feature-specs` next to your other Arcanist repos, and leave that checkout on `main`:

   ```sh
   git clone https://github.com/arcanist-cloud/feature-specs.git
   ```

2. From the folder that holds the clone, link its skill into Claude Code's skills folder:

   - macOS or Linux:

     ```sh
     mkdir -p ~/.claude/skills
     ln -s "$PWD/feature-specs/skills/spec-review" ~/.claude/skills/spec-review
     ```

   - Windows (PowerShell; a junction needs no admin rights):

     ```powershell
     New-Item -ItemType Directory -Force "$HOME\.claude\skills" | Out-Null
     cmd /c mklink /J "$HOME\.claude\skills\spec-review" "$PWD\feature-specs\skills\spec-review"
     ```

   To remove the link later: `rm ~/.claude/skills/spec-review`, or on Windows
   `cmd /c rmdir "$HOME\.claude\skills\spec-review"`. Never a recursive delete: it follows the link and empties
   your clone.

3. Run `/spec-review` on the branch (or ask for "spec review").

**Other agents:** give yours the skill's
[instructions](https://github.com/arcanist-cloud/feature-specs/blob/main/skills/spec-review/SKILL.md), and tell it
where your `feature-specs` clone is.

## Make your agent run both and fill in the PR template

Opening a PR from the command line (`gh pr create --body-file`) skips GitHub's template, so the agent has to start
from it itself. Add this line to `~/.claude/CLAUDE.md` (or your agent's own instructions file):

```markdown
- Before opening a PR in an arcanist-cloud repo, run /ponytail:ponytail-review and /spec-review on the whole branch and fix every Must fix. Start the PR description from the repo's PR template (its own `.github/PULL_REQUEST_TEMPLATE.md`, else the org's in arcanist-cloud/.github), fill in every row of its Tests and Checks table as the comment above the table says, and put both verdict lines in its Review section.
```
