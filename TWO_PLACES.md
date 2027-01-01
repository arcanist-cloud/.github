# Actions saved in more than one place

Some actions save in two places: two of our services, or a service and the blockchain. The connection can drop, or a
server can stop, after the first save and before the second. Then half of it happened. This page says how to write
such an action so that it always ends whole: all of it, or none of it.

For example, listing 5 copies of Golden Sword saves twice: solana-crypto-service holds the copies, then marketplace
saves the listing. If marketplace never hears that the hold worked, the 5 copies are held for a listing that doesn't
exist, and nobody can sell, send or use them.

**Read this when your change** calls another service and also saves something itself, sends more than one request for
one press of a button, or saves something another service answered.

## The rules

1. **One press is one request.** The server does every step. An app that sends a second request "to finish" can be
   closed, or lose its connection, in between.
   *Example:* ticking off a setup step belongs in the request that does the step, not in a second one after it.
2. **Decide what finishes it when it stops halfway, and write that in a comment.** One of these:

   | What finishes it | Use it when | Example |
   |---|---|---|
   | **Pressing again:** the same ID gives the first answer, and the missing part is saved | The person is still there, and sees that it isn't done | api's "create token" |
   | **Asking how it ended:** the service that did the first step says whether it happened | The next step depends on it | marketplace's `hold_for_listing` asks solana's `POST /ops/{key}/cancel` |
   | **A job that repeats it** | Nobody is left to press again, or nobody would notice | api's hourly community purge |

   Pressing again is safe only while the app sends the **same** ID. With a new one, the whole action happens twice. So
   check when your app makes a new ID: opening the window again, or changing a field, may do it.

   A job counts only if it finds *your* half-done rows. Check its query; don't assume it from its name.
3. **Save the mark that says "done" last,** or in the same transaction as everything else. The mark is what stops a
   second press ("This community already has a token"), so once it's saved, pressing again can't add what's missing.
4. **Save what the other service answered, not what was sent to it.** With the same ID, the other service gives its
   first answer, even if this press sent other values.
   *Example:* a token is created with 0 decimals, and the answer is lost. The admin changes decimals to 6 and presses
   again. The token still has 0, and solana's answer says so. If api saved the 6 that was typed, it would send a
   million times too much of that token. So every answer names each value the caller has to save.
5. **Undo in the opposite order.** Free or delete what the other service holds first, and your own row last. If the
   first step fails, nothing changed, and the person can press again.
   *Example:* taking a listing down frees the copies, then deletes the listing.
6. **Say what really happened.** 503 only when nothing was done; 502 when it may have been
   ([STATUS_CODES.md](STATUS_CODES.md)). Never "nothing was listed" when you don't know.

**Notifications** have this built in. In api, call `NotificationSender.send_to` in the same transaction as what it tells
of. The notification is then saved with it, sent right after, and tried again for a day if that fails.

Steps whose loss hurts nobody may simply be tried once. Say so in a comment.
*Example:* chat tries the push for a direct message once, because the message itself is waiting in the chat.

## The test to write

For each place it can stop: make the second save fail once, check that nothing claims to be done, press again, and
check that everything is there exactly once. If a second press can send other values, send other values in the test.
api's `tokens_controller_test.rb` has both: "a create whose rows can't all be written leaves none, and a repeat press
writes them", and "a repeat press with other decimals saves the token's own, on both routes".
