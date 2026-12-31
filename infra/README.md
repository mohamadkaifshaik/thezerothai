# Infrastructure

The Google Cloud projects of Dzeroth, in Terraform. CI checks the code and makes a plan. **It never applies: a person does.**

| Folder | What it is |
|---|---|
| `terraform/envs/dev`, `terraform/envs/prod` | One root per project. Same files in both; the values differ. |
| `terraform/modules/` | The building blocks both use |

| File in `terraform/envs/<env>` | Holds |
|---|---|
| `main.tf` | Which modules, joined how, and the environment variables of the API |
| `variables.tf` | Every setting with its default. Feature flags are here, and almost all default to `off`. |
| `terraform.tfvars.example` | A template for your own `terraform.tfvars`, which git ignores |
| `import_*.tf` | Resources that existed before Terraform and were adopted |

| Module in `terraform/modules` | Creates |
|---|---|
| `cloud-run-api`, `cloud-run-media-screen` | The two services |
| `firestore`, `media-buckets` | The database with its expiry rules and backups; the storage buckets |
| `speech-models` | The public bucket the app gets its speech models from ([runbook](../docs/runbooks/on-device-speech-rollout.md)) |
| `pubsub`, `scheduler` | Topics, their dead-letter queues, and the cron jobs. Both call `/internal/*` on the API. |
| `firebase`, `apikeys` | Sign-in, Hosting and app registrations; limits on the client API keys |
| `iam`, `secrets`, `project-services` | Service accounts without keys, Secret Manager, the enabled Google APIs |
| `monitoring` | Alerts, log metrics, uptime checks. Alert texts link to [docs/runbooks](../docs/README.md#runbooks). |
| `artifact-registry`, `vision-quota` | Container images; a cap on Cloud Vision |

The comment at the top of each `main.tf` explains the choices.

## Common changes

- **Turn on a flag:** raise the ceiling in `scripts/promotion/flag-ceiling.json` if needed, change the variable, and let the
  owner apply it. The order is in [development.md](../docs/guides/development.md#rules-for-contributors-and-ai-agents).
- **A new setting for the API:** read it in `backend/pkg/platform/config`, add a variable to both environments, and pass it in
  both `main.tf` files.
- **A new alert:** `modules/monitoring`. Say in its text what to do, and link a runbook.

## Watch out

- The location of a Firestore database can never be changed.
- Google gives three free Cloud Scheduler jobs per billing account. That is why new cron work rides an existing job.
- Go tests read some of these files (`media-buckets`, `variables.tf`), so a change here also runs the Go tests in CI.
- Never commit `terraform.tfvars` or state files.
- Any change under `terraform/` makes a plan, and the plan waits for the owner's approval. This README is outside that folder so
  that editing it does not.
