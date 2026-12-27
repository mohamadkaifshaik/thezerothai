# Rotate a secret

If a secret leaked, make the new one first, switch, then turn the old one off. Never paste a value into a chat, an issue or a log. This
repository is public, and so are its CI logs.

| Secret | Where it lives | If it leaks | Rotate |
|---|---|---|---|
| `cursor-hmac-key` | Secret Manager, made by Terraform | page tokens and realtime tickets can be forged, log hashes can be linked to people | below |
| RevenueCat API key and webhook secrets | Secret Manager, set by hand | Premium can be granted or read | new value in RevenueCat, new secret version, new number in the `REVENUECAT_*_REF` variables, release |
| Android upload key | GitHub environment `prod` | someone else can sign an upload, not publish it | Play Console > App integrity > Request upload key reset |
| Smoke accounts and App Check debug tokens | GitHub environments | a test account, or calls that pass App Check | change the password; delete the token in Firebase console > App Check > Apps |
| Firebase API keys in the app | public by design | nothing | check their restrictions (`modules/apikeys`) |

GitHub deploys to Google Cloud without a key, so there is none to rotate.

## cursor-hmac-key

Terraform makes the value, and the API pins the version number, so a new version does nothing until a revision asks for it.

```bash
terraform apply -replace='module.secrets.random_password.generated["cursor-hmac-key"]'
```

Run it in `infra/terraform/envs/prod`, with the usual `-var-file`, and read the plan: one new password, one new version and the API's
setting. The apply creates a revision but moves no traffic, so release as usual afterwards.

What people notice: a list that is open asks for its first page again. Log hashes change, so older lines no longer match newer ones, and the
hashes that spot repeated story votes and related reports start over.

When no revision that could still serve uses the old version:

```bash
gcloud secrets versions disable OLD_NUMBER --secret=cursor-hmac-key --project=dzeroth-prod
```

After a leak, do that at once: every revision that uses the old version stops starting, so the new one must be serving first.

## Someone's Google or GitHub account is taken over

1. Remove the account from the Google Cloud project and the repository, or sign out all its sessions.
2. Look at what it did: Cloud Audit Logs (Admin Activity) and the repository's security log.
3. Rotate every row of the table.
4. Compare the serving image's digest with the last release run. If they differ, roll back: [api-outage.md](api-outage.md) step 3.
