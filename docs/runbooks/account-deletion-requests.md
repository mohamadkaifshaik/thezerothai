# Someone asks by email to delete their account

`https://dzeroth.com/delete-account.html` promises this to anyone who cannot use the app. Google Play checks that it works.
Reply within 30 days.

1. **Check who is asking.** The email must come from the address on the account. In the Firebase console, open Authentication,
   search for that address and copy the user ID. If nothing matches, reply and ask them to write from the right address. Never
   delete an account from a handle alone: anyone can type a handle.
2. **Mention Plus.** If they pay for Plus, tell them to cancel it in Google Play. Deleting the account does not cancel it.
3. **Look at the account.** This writes nothing:

   ```bash
   cd backend && go run ./cmd/opsctl identity delete-account --project dzeroth-prod --uid USER_ID --reason "request of 2027-01-02"
   ```

4. **Delete it.** Add `--yes`, and type the project name when it asks. It cannot be undone.
5. **Keep the `audit:` line** it prints with the request. It holds a code, not the user ID.
6. **Reply** that the deletion has started and takes a few hours.

The command only marks the account. The job that runs every hour picks it up 1 to 2 hours later and deletes the same things as
Delete account in the app. Run the command of step 3 the next day: "no such account" means that it is finished. An account that is
still there after a day raises `account_delete_overdue` in Error Reporting; then follow
[pubsub-dead-letters.md](pubsub-dead-letters.md).

The email itself stays in the inbox. Delete it when you no longer need it: the privacy policy says that it has no fixed limit yet.
