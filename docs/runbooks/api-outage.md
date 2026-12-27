# API outage

For the alerts `api /health uptime check failing`, `Cloud Run 5xx`, `API slow or timing out`, `API errors are using up the availability
allowance` and `<web address> is not answering`. Commands change prod only where a step says so.

```bash
export PROJECT=dzeroth-prod REGION=$(gcloud run services list --project=dzeroth-prod --filter=metadata.name=api --format='value(region)')
```

## 1. What is broken

| `api /health` | web address | Look at |
|---|---|---|
| fails | fails | the API: steps 2 and 3 |
| fine | fails | DNS, the certificate, Firebase Hosting: step 5 |
| fine | fine | some calls only: step 2 |

## 2. Which calls, since when, on which revision

```bash
gcloud logging read 'resource.type="cloud_run_revision" AND resource.labels.service_name="api" AND severity>=ERROR' --project="$PROJECT" --freshness=1h --limit=20 --format='table(timestamp, resource.labels.revision_name, jsonPayload.rpc, jsonPayload.message)'
```

```bash
gcloud run services describe api --project="$PROJECT" --region="$REGION" --format='table(status.traffic.revisionName, status.traffic.percent, status.traffic.tag)'
```

If the errors started with a new revision, go to step 3. If every revision fails, check the
[Google Cloud status page](https://status.cloud.google.com) for Firestore, Cloud Run and Firebase Auth first.

## 3. Roll back (changes prod)

`promote-prod.yml` rolls back by itself while a promotion runs. After that it is by hand.

1. Find the revision that served before: `gcloud run revisions list --service=api --project="$PROJECT" --region="$REGION"`.
2. **Check the rollback floors before you move traffic.** `rollback_floors` in `scripts/promotion/flag-ceiling.json` names, for some
   features, the oldest commit that understands their data. An older image would mishandle it, encrypted messages above all. The image's
   tag ends in its commit: `git merge-base --is-ancestor <floor commit> <image commit>` must succeed for each floor whose feature is on,
   and for each `sticky` one. If it does not, do not roll back: fix forward.
3. Send the traffic back:

```bash
gcloud run services update-traffic api --project="$PROJECT" --region="$REGION" --to-revisions=REVISION=100
```

The web app is separate: Firebase console > Hosting > Release history > Roll back.

## 4. Stop writes or uploads (changes prod)

Use this when the API works but must not write (a bad migration, a cost spike), or when uploads are the problem. `readonly` refuses every
call that writes; `nomedia` refuses uploads only.

Terraform owns the setting: change `degraded_mode` in `infra/terraform/envs/prod/main.tf`. In an emergency use gcloud and make the same
change in Terraform the same day. Otherwise the next apply undoes it, and the next release keeps it.

```bash
gcloud run services update api --project="$PROJECT" --region="$REGION" --update-env-vars=DEGRADED_MODE=readonly --no-traffic --tag=candidate
```

```bash
gcloud run services update-traffic api --project="$PROJECT" --region="$REGION" --to-tags=candidate=100
```

The first command builds on the newest revision, not on the one that serves. If a release waits at the candidate stage, this puts it in
front of everyone. To go back, set the value to `off` the same way.

## 5. Web address only

- `curl -sI https://dzeroth.com/` and `curl -sI https://dzeroth-prod.web.app/`. If only the first fails, it is DNS or the certificate:
  Firebase console > Hosting > Custom domains.
- If both fail, the last Hosting release is broken: roll it back (step 3).
- `scripts/promotion/smoke/hosting-smoke.sh https://dzeroth.com` names the part that fails.

## 6. Afterwards

Close the incident in Monitoring. Write down the first error's time, the cause and what would have caught it earlier.
