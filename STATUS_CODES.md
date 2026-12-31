# Status codes and error words

Every Arcanist service answers with these statuses, and each one always means the same thing. web and mobile decide
what to do from the status alone (log out, retry, show "can't connect", show the error), so a status used for
something else makes the apps do the wrong thing.

Each service's contract (`swagger/v2/swagger.yaml` in api, `openapi.yaml` in the others) lists what each route sends.
This file says what each status means.

The tables come from [`status-codes.yaml`](status-codes.yaml), the one source: web and mobile turn the same file into
their lookup table (`npm run contracts`), so both react to a code the same way. Change the yaml, then run
`python .github/actions/status-codes/render.py` to rewrite the tables here ("Changing this file").

## Success

<!-- status-codes.yaml: success -->
| Status | Means | Only when | Example |
|---|---|---|---|
| 200 | Done, here's the answer. The default for reads, updates and creates. |  | `GET /api/v2/current-user` |
| 201 | Created something new. | the route can also answer 200 for "it already existed" | chat `POST /dm/rooms`: 201 new room, 200 your existing 1:1 with that person |
| 202 | Started, not finished: ask again (send the same request with the same key). |  | a token mint still running; a quest waiting for an admin |
| 204 | Done, nothing to send back. | the apps read no answer from the route | api's tracking ping; removing a block |
<!-- /status-codes.yaml -->

When in doubt, 200 with `{ "success": true }`: a 204's empty body breaks app code that reads the answer.

## Errors

<!-- status-codes.yaml: errors -->
| Status | Means | Not for | The apps | The person sees | Only when |
|---|---|---|---|---|---|
| 400 | The request is malformed: a missing or wrong field, bad JSON. | a rule saying no (422) | `show-error`; retried first: `none`; outbox: `refused` | The server's sentence. |  |
| 401 | Not logged in: no token, or it's expired or revoked. | "not allowed" (403) | `refresh-then-retry-once`; retried first: `none`; outbox: `stop` | Nothing, when the refresh works; otherwise the sign-in page. | the login itself is missing, expired or revoked |
| 403 | Logged in, but not allowed. | "not logged in" (401) | `show-error`; retried first: `none`; outbox: `refused` | The server's sentence. |  |
| 404 | It doesn't exist, or the caller may not know it does (a community someone is banned from answers 404, like one that's gone). | a missing setting or relation that should exist (500) | `show-error`; retried first: `none`; outbox: `refused` | The screen says so ("This community isn't available") or goes back. |  |
| 409 | Conflicts with the current state: a used key, already opened. |  | `show-error`; retried first: `none`; outbox: `refused` | The server's sentence. |  |
| 422 | Well-formed, but a rule says no: a limit, a balance, an expired invite, a wrong quest answer. | a malformed request (400) | `show-error`; retried first: `none`; outbox: `refused` | The server's sentence. |  |
| 429 | Too many requests: try again later, with a `Retry-After` header. | a daily or count limit (422: retrying won't help) | `show-error`; retried first: `none`; outbox: `retry` | The server's sentence; a message in the outbox waits and goes later. |  |
| 500 | Our fault: a bug or broken data. | anything the person can fix | `show-error`; retried first: `none`; outbox: `refused` | The server's sentence ("Something went wrong. Please try again." when it has none). |  |
| 502 | A service we depend on, our database included, failed or answered wrongly, or its connection dropped during a write: what was asked may or may not have happened. | nothing was done (503) | `cant-connect`; retried first: `reads-and-keyed`; outbox: `retry` | A little more spinner if a retry works; otherwise "Can't connect to Reactive at this time". |  |
| 503 | Nothing was done; try again: our database or a service we depend on can't be reached (or its connection dropped during a read), this server is restarting, or a setting it needs isn't configured here. May carry `Retry-After`. | anything after something was saved (502) | `cant-connect`; retried first: `any`; outbox: `retry` | A little more spinner if a retry works; otherwise "Can't connect to Reactive at this time". | nothing was done, so sending the request again can't do it twice |
| 504 | A service we depend on didn't answer in time: what was asked may or may not have happened. |  | `cant-connect`; retried first: `reads-and-keyed`; outbox: `retry` | A little more spinner if a retry works; otherwise "Can't connect to Reactive at this time". |  |
| no answer | Nothing answered: no connection, a timeout, or our servers can't be reached at all. |  | `cant-connect`; retried first: `reads-and-keyed`; outbox: `retry` | A little more spinner if a retry works; otherwise "No internet connection" offline, or "Can't connect to Reactive at this time". |  |
| other | Any status not listed here, such as a proxy's 413. |  | `show-error`; retried first: `none`; outbox: `refused` | The server's sentence ("Something went wrong. Please try again." when it has none). |  |
<!-- /status-codes.yaml -->

What the apps do, by name:

<!-- status-codes.yaml: actions -->
| Action | Means |
|---|---|
| `show-error` | Show the server's `error` (or its `message`) in a toast or on the screen. |
| `cant-connect` | Show "Can't connect to Reactive at this time" (or "No internet connection" when the phone or browser is offline), whatever the body says. |
| `refresh-then-retry-once` | Refresh the login and send the request once more. If the refresh is refused, log out. |
| `locked-screen` | Go to the locked screen (the account is scheduled for deletion). |
| `logout` | Log out. |
| `keep-session` | Keep the person logged in; the next request tries again. |
| `reconnect` | Wait and reconnect (1 s, 2 s, 4 s ... up to 30 s). Never log out. |
| `refresh-then-reconnect` | Refresh the login once, then reconnect. |
| `stop` | Stay disconnected. |
<!-- /status-codes.yaml -->

<!-- status-codes.yaml: retries -->
| Retried first | Means |
|---|---|
| `none` | No request is sent again. |
| `any` | Any request is sent again, writes included. |
| `reads-and-keyed` | Reads (GET) and requests with an `Idempotency-Key` are sent again. Other writes aren't, because the first one may have been saved. |
<!-- /status-codes.yaml -->

<!-- status-codes.yaml: outbox -->
| Outbox | Means |
|---|---|
| `retry` | Waits (2 s, 4 s ... up to 5 minutes) and sends again. |
| `stop` | Stops sending until the app comes back to the front or the page changes; the screen is moving anyway. |
| `refused` | Marks it "Not sent" (a like goes back to what the server has), and the next one in its line goes. |
<!-- /status-codes.yaml -->

<!-- status-codes.yaml: timing -->
A request the apps send again by themselves waits 0.5 s, 1 s, then 2 s before each new try (3.5 s in all). A `Retry-After` of 5 s or less replaces the wait; a longer one ends the tries.
<!-- /status-codes.yaml -->

Rules:
- **503 means nothing was done.** The apps resend a 503 by themselves, so a 503 after something was saved would
  save it twice. If something may have been saved, it's 502 (or 504 for a timeout).
- **Never 401 for "not allowed".** The apps refresh the token and may log the person out.
- **Never 200 with an error inside** (`{ "success": false }` with 200). The apps show it as data: an empty list instead of "Couldn't load".
- **Never forward another service's error unchanged.** Its status means something different to the apps here (its 401 is about *our* secret, not the person's login): answer 502 with your own `{ error }`.

## Error body

Every error is one shape:

```json
{ "error": "This invite has expired and cannot be used." }
```

`error` is a sentence a person can read: the apps show it in the toast. Never an exception's own text
("undefined method '[]' for nil"): log that, and send a fixed sentence.

Every api and chat error has `error` (a few add data next to it, like the under-13 answer's `message`).
solana-crypto-service and react-purchase still send `{ "success": false, "message" }` on some routes;
the apps show `message` when there's no `error`, but new code sends `{ "error" }`.

The apps show the `error` of a refusal as is. For no answer, or a 502, 503 or 504, they show "Can't connect to Reactive
at this time" whatever the body says: there, `error` is for logs and the words below, not for people.

## Database errors

Every service with a database answers its errors the same way:

| What happened | Status | `error` |
|---|---|---|
| No connection could be made (it's down, or the connection pool is full) | 503 | `The database is unavailable, try again` |
| The connection dropped during a read | 503 | the same |
| The connection dropped during a write: it may or may not have been saved | 502 | the same |
| Any other database error | 500 | the route's own sentence |

The first request after a database restart shouldn't fail at all: test a pooled connection before using it
(SQLAlchemy's `pool_pre_ping`), or treat a dropped one as above.

A server that's stopping answers what still arrives with 503 `Restarting, try again`, after finishing the requests
already running.

## Words the apps react to

These exact `error` values change what the apps do, or did in builds still in use. Never reword them; a new one goes
here first. A word's row wins over its status's row.

<!-- status-codes.yaml: words -->
| Status | `error` | Sent by | The apps | The person sees |
|---|---|---|---|---|
| 401 | `Token has expired` | api (and every service that asks api's `GET /api/v2/whoami`) | `refresh-then-retry-once`; retried first: `none`; outbox: `stop` | Nothing, when the refresh works; otherwise the sign-in page. |
| 403 | `account_pending_deletion` | the same | `locked-screen`; retried first: `none`; outbox: `stop` | The locked screen. |
| 503 | `Auth service unavailable` | the same, when api or jwt-server couldn't check the token | `cant-connect`; retried first: `any`; outbox: `retry` | A little more spinner if a retry works; otherwise "Can't connect to Reactive at this time". Never a logout. |
<!-- /status-codes.yaml -->

api also sends 403 `age_verification_required` to someone who hasn't answered the birthdate step. The apps don't
react to the word: they send that person to the step from the account's own `age_verified`.

## The login refresh

What the apps do with the answer to their own refresh (jwt-server `POST /refresh-token`), which a 401 and a socket's
`Authentication required` start:

<!-- status-codes.yaml: refresh -->
| Status | The apps | The person sees |
|---|---|---|
| 401 | `logout` | The sign-in page. |
| 403 | `logout` | The sign-in page. |
| other | `keep-session` | Nothing changes; the next request refreshes again. |
| no answer | `keep-session` | Nothing changes; the next request refreshes again. |
<!-- /status-codes.yaml -->

## Sockets (chat)

The first row that matches wins.

<!-- status-codes.yaml: sockets -->
| Close code | Reason | Means | The apps |
|---|---|---|---|
| 1008 | `Authentication required` | the token is missing or expired | `refresh-then-reconnect` |
| 1008 | any | refused for good (not a member, no access, the channel was deleted, or api's 403 word) | `stop` |
| 1013 | any | api couldn't check the token or the access, or the person sent too many requests this minute | `reconnect` |
| other | any | anything else (1001 a restart, 1006 a dropped connection, 1011 our fault) | `reconnect` |
<!-- /status-codes.yaml -->

## Changing this file

`status-codes.yaml` changes first, in its own pull request, with the tables here rewritten from it, and the code
follows. A service or app that needs a status it doesn't list, a new meaning for one, or a new word the apps react to
waits until that pull request has merged. web and mobile pick the change up with their next `npm run contracts`.

How that's held:
- **The tables:** the "Status codes test" fails a pull request whose tables here aren't what `render.py` writes from
  the yaml.
- **Statuses:** "Statuses are in STATUS_CODES.md" (`.github/actions/status-codes`), in every backend's "Frontends still
  compile", fails a contract that lists a status the yaml doesn't, a 2xx that answers `success: false`, or a route
  whose only error entry is `default`. Each backend's tests fail an answer whose status its contract doesn't list, so
  every route lists each status it sends: a `default`-only route would let any status pass.
- **What a status does to the apps:** the same job writes a report into the run's summary, a row for each status the
  pull request adds to a route or describes differently: what the apps do, what the person sees, and the yaml's "only
  when". Run it before pushing with `python .github/actions/status-codes/check.py <contract> --base <the contract on
  main>`.
- **Meanings and words:** no machine can check that a route's status means what the yaml says. The "Statuses and
  errors" row of every pull request's checklist asks for it, and the spec-review skill, which runs before every pull
  request, reads the report and checks each "only when" against the code.
