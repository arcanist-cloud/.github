# PR reviews

Before a PR in any Arcanist repo is ready, its author's AI agent runs two reviews on the whole branch, and the PR's
**Review** section gets each one's verdict line.

| Review | Checks | Verdict line, for example |
|---|---|---|
| `ponytail-review` | The code: bugs, security, load, tests, code that shouldn't exist. | `ponytail-review 3f2a1c0: Ship. Fixed 1 (double send).` |
| `spec-review` | The change against the [feature specs](https://github.com/arcanist-cloud/feature-specs) and, in web and mobile, the app's feature map. In a backend, also that every API name the branch makes old is [marked as old](DEPLOYS.md#marking-an-old-api-name). | `spec-review 3f2a1c0: Specs: in sync.` In a backend: `spec-review 3f2a1c0: Specs: in sync. Old API names: none.` |

Run both on the same range: `origin/<default branch>...HEAD` (`dev` for arcanist-fullstack, `main` for the rest).
Fix every Must fix. Give each Should fix you skip a one-line reason in the Review section, and run the review again
on the new commit after a non-trivial fix. A `Specs: needs update` verdict means the spec PR in feature-specs merges first.
`Old API names: not marked` means the branch marks them before its PR opens.

**Merge on green.** Every PR also runs "PR description is filled in": it's red while a row of the Tests and Checks
table still says "In this PR, …", is marked ❌ or has no mark, or while the Review section has no `ponytail-review`
or `spec-review` verdict line. GitHub Free can't stop a merge, so it's on whoever merges: wait until every check has
finished green. Merging on red needs a written reason in the PR.

## Set up, once per computer (Claude Code)

Run one box from the folder that holds your Arcanist repos. Each step skips itself if it's done, so running it again
is safe, and it's how you get later changes to the rules.

macOS or Linux:

```sh
[ -d feature-specs ] || git clone https://github.com/arcanist-cloud/feature-specs.git
mkdir -p ~/.claude/skills
[ -e ~/.claude/skills/spec-review ] || ln -s "$PWD/feature-specs/skills/spec-review" ~/.claude/skills/spec-review
claude plugin marketplace add DietrichGebert/ponytail
claude plugin install ponytail@ponytail
curl -fsSL https://raw.githubusercontent.com/arcanist-cloud/.github/main/AGENT_RULES.md -o ~/.claude/arcanist-rules.md
grep -qsxF '@~/.claude/arcanist-rules.md' ~/.claude/CLAUDE.md || printf '\n%s\n' '@~/.claude/arcanist-rules.md' >> ~/.claude/CLAUDE.md
```

Windows (PowerShell; the junction needs no admin rights):

```powershell
if (-not (Test-Path feature-specs)) { git clone https://github.com/arcanist-cloud/feature-specs.git }
New-Item -ItemType Directory -Force "$HOME\.claude\skills" | Out-Null
if (-not (Test-Path "$HOME\.claude\skills\spec-review")) { cmd /c mklink /J "$HOME\.claude\skills\spec-review" "$PWD\feature-specs\skills\spec-review" }
claude plugin marketplace add DietrichGebert/ponytail
claude plugin install ponytail@ponytail
Invoke-WebRequest https://raw.githubusercontent.com/arcanist-cloud/.github/main/AGENT_RULES.md -OutFile "$HOME\.claude\arcanist-rules.md"
if (-not (Select-String -Quiet -SimpleMatch '@~/.claude/arcanist-rules.md' "$HOME\.claude\CLAUDE.md" -ErrorAction SilentlyContinue)) { Add-Content -Encoding utf8 "$HOME\.claude\CLAUDE.md" "`n@~/.claude/arcanist-rules.md" }
```

What it does:

- **spec-review:** clones `feature-specs` (a private repo: you need access to arcanist-cloud) and links its skill into
  Claude Code's skills folder. A link, not a copy, so `git pull` in the clone keeps it current, and it finds the specs
  next to itself. Leave that clone on `main`.
- **ponytail-review:** installs the ponytail plugin. It also turns on "ponytail mode" (lean code) in every session;
  `/ponytail lite` softens it, and "stop ponytail" turns it off for that session.
- **The rules:** saves [AGENT_RULES.md](AGENT_RULES.md) as `~/.claude/arcanist-rules.md` and imports it from
  `~/.claude/CLAUDE.md` with one `@` line. That's what makes your agent run both reviews, fill in the template (which
  `gh pr create --body-file` skips) and merge on green. If your `~/.claude/CLAUDE.md` still has the older one-line rule
  from this page ("Before opening a PR in an arcanist-cloud repo, …"), delete it: the import replaces it.
- **What it changes on your computer:** each run replaces `~/.claude/arcanist-rules.md` with the latest copy, so keep
  your own rules out of it. Your `~/.claude/CLAUDE.md` gets the `@` line added once, after an empty line (in case the
  file doesn't end with a newline), and nothing else in it changes.

Then run `/ponytail:ponytail-review` and `/spec-review` on the branch.

To remove the spec-review link later: `rm ~/.claude/skills/spec-review`, or on Windows
`cmd /c rmdir "$HOME\.claude\skills\spec-review"`. Never a recursive delete: it follows the link and empties your
clone.

## Cursor and other agents

They don't read `~/.claude/CLAUDE.md` or its skills, so give them the same three things yourself:

- **The rules:** paste [AGENT_RULES.md](AGENT_RULES.md) into the agent's own instructions. In Cursor: Settings →
  Rules → User Rules. Without it, the agent writes its own description, and "PR description is filled in" fails.
- **ponytail-review:** its [review instructions](https://github.com/DietrichGebert/ponytail/blob/main/skills/ponytail-review/SKILL.md).
- **spec-review:** the skill's [instructions](https://github.com/arcanist-cloud/feature-specs/blob/main/skills/spec-review/SKILL.md),
  and where your `feature-specs` clone is.
