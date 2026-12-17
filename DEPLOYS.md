# Deploys that never break users

How to change an API, a database or an app while people are using it. Find your change in
[the recipes](#the-recipes), and use the rest of the page when you promote to prod or roll back.

## The rule

**Every change must work next to the versions that run beside it.** There are always some:

| What runs beside your change | Why | Example of it going wrong |
|---|---|---|
| The previous version of the same backend | Migrations run first. Until the new pods are ready, the old ones keep answering on the **new** database. After a rollback, they do so for good. | A migration renames a table. Every request of the old pods that reads it answers 500. |
| Every iOS version we still allow | People update when they like, down to [the minimum](#the-minimum-ios-version). Apple's reviewer also tests each new version against prod. | api deletes a route that iOS 1.0.3 calls. Reporting a user stops working on those phones. |
| Web in prod, and tabs left open | A tab keeps running the code it loaded, until it's reloaded. | api deletes a field, and yesterday's tab shows an empty list. |
| The other backends in prod | Each one is promoted on its own. | api starts sending `operationType` to a solana-crypto-service that only reads `kind`. Every mint fails. |

So a breaking change is never one step. It's three:

1. **Expand:** add the new name, keep the old one working, and mark the old one as going away.
2. **Move the clients:** web, mobile and the other backends use only the new name.
3. **Contract:** delete the old name, once nothing still running uses it.

For example, api's lists used to be paged with `page`, and now use `next_page_token`. api accepts both today, and marks
`page` as deprecated. Web and mobile move to sending only `next_page_token`. api deletes `page` once no allowed iOS
version and no web in prod sends it.

**The order is always: backend to prod, then the clients' release, then the cleanup.** A client release may only use
what prod already serves.

## The recipes

In this table, a **release** is one promotion to prod, not one build. If api goes from 1.0.196 to 1.0.199 in one
promotion, that's one release, however many PRs are in it. Two steps that reach prod in the same promotion protect
nobody.

| Change | First release | Later |
|---|---|---|
| **Rename or remove an API field, parameter or route** | Add the new one. Keep the old one working, [marked as deprecated](#marking-an-old-api-name). | Delete it when no allowed iOS version, web in prod or other backend in prod uses it. |
| **Add a route or field the apps need** | The backend, to prod. | Then the web or iOS release that uses it. |
| **Require something new in a request** | Accept requests without it, as the old apps send them. | Require it when no allowed app version leaves it out. |
| **Start sending something new to another backend** | The receiver accepts both the old and the new form. | Then the sender sends the new form, and the receiver drops the old one after that. |
| **Add a column** | Let it be empty, or give it a default: the old pods insert rows without it. | Make it required once every running version fills it in. |
| **Drop a column** | Stop using it, and [add it to the ignore list](#ignoring-an-old-column). | Drop it in the next release, once prod runs the version that ignores it. |
| **Rename a column** | Usually, don't: rename it in the code only (`alias_attribute` in Rails, `@map` in Prisma, `Column("old_name")` in SQLAlchemy). No migration, no risk. | If the database must change, it takes four releases: (1) add the new column and write both; (2) copy old to new for every row, read the new one, still write both; (3) stop using the old one, as in "Drop a column"; (4) drop it. |
| **Change a column's type** | Treat it as a rename: a new column with the new type. Changing it in place usually rewrites the whole table, and nobody can save to it meanwhile. Making a text column longer is the usual exception. | As in "Rename a column". |
| **Make a column's rules stricter** (required, shorter, fewer allowed values) | Stop writing the values that will no longer be allowed, and fix the rows that have them. | Make it stricter once no running version writes the old values. |
| **Rename a table** | Usually, don't: rename it in the code only (`self.table_name`, `@@map`, `__tablename__`). | If the database must change, the migration renames it and creates a view with the old name, and its comment names the release that drops the view. Rehearse it on a throwaway database first, old version included. In api, Rails finds no primary key on a MySQL view, so the model needs `self.primary_key = "id"` one release earlier. |

### Marking an old API name

Mark it in the backend's contract, `openapi.yaml`, with `deprecated: true` and `x-replaced-by`, the name to use instead.
(api's contract is generated, so mark it in the request spec and run `bundle exec rake rswag:specs:swaggerize`.)

```yaml
- { name: limit, in: query, deprecated: true, x-replaced-by: per, schema: { type: integer } }
```

If nothing replaces it, write `x-replaced-by: null`. New code never uses a deprecated name.

Mark the old name in the same PR that adds its replacement, in every route that has it. The `spec-review` skill checks
this on every backend branch ([question 9](https://github.com/arcanist-cloud/feature-specs/blob/main/skills/spec-review/SKILL.md)).
On the PR, "Old names are marked" fails when a mark is incomplete: no `x-replaced-by`, a replacement that isn't beside
it or is old itself, or a description that says "old name" or "older builds" while the name it calls old isn't marked
there. For example, `attribute_id` described as "old name: trait_id" needs a marked `trait_id` beside it. It also fails
when the PR deletes a name that prod still serves and `main` never marked as old, and it lists the lines in the other
backends that mention each deleted name, for you to check.

The [Deploy status issue](#what-checks-this-and-where-to-look) shows ✅ Now next to each name that no app uses any more.
"Old names are marked" also fails when the PR deletes a name prod serves that the issue doesn't show as ✅ Now: an
allowed iOS version or web in prod still uses it, or the issue doesn't list it yet (it does once `main` marks it and the
next deploy refreshes the issue). Search the other backends for it too: the issue only looks at the apps.

### Ignoring an old column

Only a backend reads its own database, so an old column never waits for app versions. It waits for one thing: the
backend version that still reads it has left prod.

1. **Check that rows can be saved without it.** If the column is required and has no default, every insert fails as
   soon as your code stops filling it in. In the same PR, let it be empty or give it a default the old version can
   read.
2. **Ignore it,** with a comment that says what replaces it and which version started ignoring it. The
   [Deploy status issue](#what-checks-this-and-where-to-look) reads this comment, so keep its form:
   `no replacement; ignored since <service> 1.0.N`, or `replaced by <table>.<column>; ignored since <service> 1.0.N`.

   Rails, in the model, one line per column:

   ```ruby
   self.ignored_columns += %w[legacy_flag] # no replacement; ignored since api 1.0.197
   ```

   Prisma, in `schema.prisma`:

   ```prisma
   legacyFlag Boolean? @ignore // no replacement; ignored since chat 1.0.70
   ```

   Python: delete the column from the model, and list it in `alembic/env.py`, so `alembic check` doesn't ask for it to
   be dropped yet. Pass `include_object=include_object` to both `context.configure` calls:

   ```python
   IGNORED_COLUMNS = {
       "marketplace_listings.legacy_flag",  # no replacement; ignored since marketplace 1.0.136
   }

   def include_object(object, name, type_, reflected, compare_to):
       return not (type_ == "column" and f"{object.table.name}.{name}" in IGNORED_COLUMNS)
   ```

   **N is the version your merge will build:** the repo's newest tag plus one. If another PR merges first, correct it.
   Too high only means waiting longer. Too low can drop the column while prod still reads it.
3. **Drop it** once prod runs 1.0.N or newer: one PR with the migration, which also removes the ignore entry. Don't
   merge it earlier, or both steps can reach prod in one promotion. The migration lint can't see what prod runs, so it
   stops every drop: add [an exception](#the-migration-lints-exceptions), with the ignore comment as its reason.

### The migration lint's exceptions

In every backend with a database, a PR's tests fail when its new migration drops, renames or retypes something, or makes
a column required. When that's safe, or an [accepted blip](#accepting-a-short-blip), say why in a comment and tell the
lint to skip that one change.

Prisma, in `migration.sql` (the failed check names the rule to skip, here `ban-drop-column`):

```sql
-- no replacement; ignored since chat 1.0.70
-- squawk-ignore ban-drop-column
ALTER TABLE "Message" DROP COLUMN "legacyFlag";
```

Python: the lint reads the SQL your migration sends, not its Python comments. So write that change as SQL:

```python
op.execute("""
    -- no replacement; ignored since marketplace 1.0.136
    -- squawk-ignore ban-drop-column
    ALTER TABLE marketplace_listings DROP COLUMN legacy_flag
""")
```

api:

```ruby
# no replacement; ignored since api 1.0.197
safety_assured { remove_column :users, :legacy_flag, :boolean }
```

In api, raw SQL (`execute`) always needs `safety_assured` too, because the lint can't read it.

### Accepting a short blip

Sometimes two releases cost more than a minute of errors on something few people use. That's allowed when it's written
down. The migration lint's exception carries the reason, and whoever promotes reads it first:

```sql
-- Accepted blip: ~1 min of errors on the list of direct messages; deploy at a quiet hour.
-- squawk-ignore ban-drop-column
ALTER TABLE "DmRoom" DROP COLUMN "legacyTopic";
```

A release with an accepted blip can't be rolled back without breaking that feature again. If it goes wrong, fix it
with a new version.

## Promoting to prod

A merge to a backend's `main` deploys dev. Prod moves when a PR in
[helm-charts](https://github.com/arcanist-cloud/helm-charts) changes `image.tag` in
`helm-charts/<service>/values-prod.yaml`.

- **About once a week.** Small jumps rarely need a special order, and cleanups come sooner.
- **Prod only runs combinations that dev already ran.** If api 1.0.199 ran on dev next to solana-crypto-service
  1.0.362, prod needs solana-crypto-service 1.0.362 or newer before api 1.0.199.
- **When the order matters, promote in waves:** one PR per wave, the backend that gets called before the one that calls
  it. Merge the next wave when the previous one is **live**, not just merged. Each service deploys on its own timer, so
  two PRs merged together can go live in either order. To see what's live:
  `kubectl --context reactive -n main get deployments -o wide` (the image's tag, and the pods ready).
- **Read the accepted blips** in the migrations you're promoting, and pick a quiet hour if there are any.

## Rolling back

| What | How |
|---|---|
| A backend | Revert the `image.tag` line in its `values-prod.yaml`, in a helm-charts PR. |
| Web | Amplify console → the app → `main` → Deployments → Rollback, which takes seconds. We haven't used it yet: if it isn't there, revert the release on web's `main`, which rebuilds. |
| iOS | It can't be rolled back. Fix it in a new version. |

- **Go back one release at most.** If it followed the recipes, the previous version still works on today's database.
- **Undo the newest change first.** If web was released after api because it needs the new api, roll web back before
  api. If an iOS version already needs the new api, don't roll api back: fix it with a new version.
- **Never run a down-migration in prod.** The old version works without it, and it can delete what people just saved.
- **jwt-server, marketplace, notifications and npc need an extra setting** if the version you're leaving ran a migration.
  Their migration job runs before the pods change, and the old version's job stops with "Can't locate revision", so the
  rollback never happens. In the same PR, switch the job off in `values-prod.yaml`, and switch it back on when you
  next move that service forward:

  ```yaml
  migration:
    enabled: false
  ```

## The minimum iOS version

`MIN_IOS_APP_VERSION` in
[api's `values-prod.yaml`](https://github.com/arcanist-cloud/helm-charts/blob/main/helm-charts/api/values-prod.yaml) is
the oldest iOS version we allow. Anyone on an older one sees "Update Required" and can't go on.

- **Never raise it before that version is live on the App Store.** "Pending review" isn't live: everyone would be told
  to update to something they can't get.
- **A developer raises it,** in a helm-charts PR, once the newer version is live: the
  [Deploy status issue](#what-checks-this-and-where-to-look) shows which version is live. After 2 months without a
  raise, it recommends one.
- Raising it is what lets old API names be deleted.

## What checks this, and where to look

Some of this is still being built (project G3; the P numbers are its work packages). Until a row says "today", the
person who makes the change checks it.

| What | What it tells you | Works |
|---|---|---|
| "Frontends still compile", on backend PRs | Whether the newest web and mobile code compiles with your contract, including the paths and query parameters they send | today |
| Web and mobile's API types | Leave deprecated names out, so new code can't use them | today |
| "Calls only what prod serves", on web and iOS releases | Whether the release uses something prod doesn't have yet. Web: on every pull request into `main`, and by hand on `dev` (Actions → Release check). iOS: in Actions → iOS release, before it builds | today |
| Migration lint, in each backend PR's tests | Whether a migration breaks the version still running. It can't judge a new unique index or check constraint: make sure yourself that the old version never saves what it rejects | today |
| "Old names are marked", on backend PRs that change the contract | Whether each old name in the contract says what replaces it, whether a name described as old is marked, and whether a deleted name that prod serves was marked first and is no longer used by an allowed iOS version or web in prod (from the Deploy status issue) | today |
| A "live" tick (`argocd/<app>`) on the helm-charts commit Argo deployed | Whether a promotion is live, not just merged. Argo deploys only the newest of commits merged close together, so the tick may be on a later commit than yours | today |
| The prod-bump check, on helm-charts PRs | What has to be promoted first, the migrations that will run, and whether the minimum is safe to raise | today |
| The **[Deploy status](https://github.com/arcanist-cloud/helm-charts/issues/121)** issue, pinned in helm-charts | What's live on dev, prod and the App Store, which old names and columns can go, and when to raise the minimum, in full | today |
| The **Versioning** page in arcanist-internal | The same, in plain words | coming in G3 P13 |
