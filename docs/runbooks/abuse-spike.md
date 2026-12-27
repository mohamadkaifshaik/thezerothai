# Abuse or traffic spike

For the alerts `api requests > N/hour, flood or abuse`, `Refused sign-in tokens`, `App Check failures` and an unexpected budget email. A
request answered with 429 is still billed, so a flood costs money even when every limit holds.

## 1. Who and what

```bash
export PROJECT=dzeroth-prod
```

Refused calls by limit. `limit_name` is a daily limit, `rate_limit` says which per-minute limit (`user` or `ip`):

```bash
gcloud logging read 'resource.labels.service_name="api" AND jsonPayload.message="request" AND (jsonPayload.limit_name:* OR jsonPayload.rate_limit:*)' --project="$PROJECT" --freshness=1h --limit=1000 --format='value(jsonPayload.rpc, jsonPayload.limit_name, jsonPayload.rate_limit)' | sort | uniq -c | sort -rn | head -20
```

Busiest callers:

```bash
gcloud logging read 'resource.labels.service_name="api" AND jsonPayload.message="request"' --project="$PROJECT" --freshness=15m --limit=5000 --format='value(jsonPayload.uid_hash, jsonPayload.client_platform, jsonPayload.app_check_failed)' | sort | uniq -c | sort -rn | head -20
```

`uid_hash` is a keyed hash. To check a person you suspect: `opsctl community loghash --user UID`. An empty `uid_hash` is a call without a
sign-in. Client addresses are in Cloud Run's own request log (`httpRequest.remoteIp`).

## 2. What to do

| What you see | Do |
|---|---|
| One or a few accounts | `opsctl suspend-user` (dry run first) |
| Many calls that fail App Check | They come from outside the app. Enforce App Check only when real users no longer fail it: watch the `app_check_failed` metric by platform. |
| New accounts in numbers | Firebase console > Authentication: look at the providers used. Block the domain or turn the provider off for now. |
| Uploads | `nomedia`: [api-outage.md](api-outage.md) step 4 |
| Cost still climbs | `readonly`: the same step |

The instance limit (`max_instance_count` in Terraform) caps the bill. **Do not raise it during an attack.**

## 3. Afterwards

Check the bill two days later; it lags. If a limit was too loose, change its default in `backend/pkg/platform/config` with a test.
