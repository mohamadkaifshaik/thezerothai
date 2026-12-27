# Pub/Sub dead letters

For the alerts `Pub/Sub messages dead-lettered` and `Background work waiting or failing`. A message that fails too often (5 times, 10 for
`jobs`) moves to `<topic>-dlq` and is kept there for 7 days. The topics are `jobs` and `notifications-fanout`.

## 1. Fix the cause first

A replay into a handler that still fails comes straight back.

```bash
export PROJECT=dzeroth-prod TOPIC=jobs
```

```bash
gcloud logging read 'resource.labels.service_name="api" AND (jsonPayload.message="internal_auth_rejected" OR (severity>=ERROR AND jsonPayload.rpc!~"^/"))' --project="$PROJECT" --freshness=1d --limit=20 --format='table(timestamp, jsonPayload.rpc, jsonPayload.message, jsonPayload.reason)'
```

`internal_auth_rejected` on every delivery means the push account or the audience is wrong: compare `INTERNAL_OIDC_AUDIENCE` with the
subscription's audience.

## 2. Is a replay needed

The `publish-scheduled` tick sends stuck outbox work again, and `daily-maintenance` does the same for account jobs at 03:00 UTC. Replay when
that is too late, or for `notifications-fanout` events people still need. A push that is a day late is worse than none.

## 3. Look at the messages

The dead-letter topics have no subscription. A new one starts empty; moving it back in time makes the kept messages readable.

```bash
gcloud pubsub subscriptions create "$TOPIC-replay" --project="$PROJECT" --topic="$TOPIC-dlq" --ack-deadline=600
```

```bash
gcloud pubsub subscriptions seek "$TOPIC-replay" --project="$PROJECT" --time="$(date -u -d '7 days ago' +%Y-%m-%dT%H:%M:%SZ)"
```

```bash
gcloud pubsub subscriptions pull "$TOPIC-replay" --project="$PROJECT" --limit=20 --format=json > dead.json
```

`dead.json` holds user ids. Keep it off shared places and delete it at the end. `jq -r '.[].message.data | @base64d' dead.json` prints it.

## 4. Replay (changes prod)

Send one, look at the log, then the rest. A job may run twice: the handlers expect that, because Pub/Sub delivers more than once anyway.

```bash
jq -r '.[0].message.data | @base64d' dead.json | gcloud pubsub topics publish "$TOPIC" --project="$PROJECT" --message="$(cat)"
```

If a message has attributes (`jq '.[0].message.attributes' dead.json`), pass the ones that do not start with `CloudPubSub` with
`--attribute`.

## 5. Clean up

```bash
gcloud pubsub subscriptions delete "$TOPIC-replay" --project="$PROJECT"
```
