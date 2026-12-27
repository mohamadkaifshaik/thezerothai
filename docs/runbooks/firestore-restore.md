# Restore Firestore data

Prod keeps every version of the last 7 days (point-in-time recovery) and a weekly backup for 14 days. The API reads the `(default)` database
only, and that one cannot be deleted. So a restore goes into a second database first, and the lost documents are copied back.

**Stop the damage first:** `readonly`, [api-outage.md](api-outage.md) step 4. Write down the time (UTC) before the damage.

A restore brings back deleted data, also of people who deleted their account since. Step 4 is not optional.

## 1. Get the old data into a second database

```bash
export PROJECT=dzeroth-prod
```

Within 7 days, at a whole minute:

```bash
gcloud firestore databases clone --project="$PROJECT" --source-database='projects/dzeroth-prod/databases/(default)' --snapshot-time=2027-01-31T10:20:00Z --destination-database=restored
```

Older, from a backup:

```bash
gcloud firestore backups list --project="$PROJECT"
```

```bash
gcloud firestore databases restore --project="$PROJECT" --source-backup=projects/PROJECT/locations/LOCATION/backups/BACKUP_ID --destination-database=restored
```

Compare a few documents in the console before you go on.

## 2. Copy back only what was lost (changes prod)

For a few documents, copy them by hand in the console. For whole collections, export and import. The import overwrites documents that have
the same path and leaves the others alone, so name only the damaged collections. Use a bucket in the database's location that nobody else
can read.

```bash
gcloud firestore export gs://BUCKET/restore --project="$PROJECT" --database=restored --collection-ids=posts
```

```bash
gcloud firestore import gs://BUCKET/restore --project="$PROJECT" --database='(default)' --collection-ids=posts
```

## 3. Counters

Counters may no longer match: [engagement-counter-repair.md](engagement-counter-repair.md) and `opsctl graph-verify`.

## 4. Delete again what people deleted

List the accounts deleted between the snapshot and now. The `Firebase Auth mutations` audit log has them. For each, check that no profile,
posts or messages came back, and run the purge commands of `opsctl` for those that did.

## 5. Clean up

Delete the `restored` database and the export: both hold personal data and cost money. Turn `readonly` off.

## Practice

Do step 1 once in prod before launch and after big schema changes. It changes nothing people see. Note how long it took here:

| Date | Source | Time to a readable copy |
|---|---|---|
| | | |
