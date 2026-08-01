# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project overview

A small "AI Support Hub" demo: a static HTML frontend submits support-ticket text to a FastAPI backend, which calls Vertex AI Gemini to classify/summarize the ticket. All infrastructure is provisioned via Terraform on GCP. There is no CI/CD, test suite, or linter configured in this repo — deployment is done manually via Terraform + `gcloud`/`docker`.

Three top-level pieces:
- `backend/` — FastAPI service (`app/main.py`, `app/ai_service.py`), containerized for Cloud Run.
- `frontend/` — single static `index.html` (no build step) served from a GCS bucket behind a CDN.
- `deployment/` — Terraform root module + `modules/` (network, iam, database, compute, frontend_edge).

## Commands

### Backend (local dev)
```bash
cd backend
pip install -r requirements.txt
uvicorn app.main:app --reload --port 8080
```
No test suite or linter is configured for the backend.

### Backend (container build)
```bash
cd backend
docker build -t asia-south1-docker.pkg.dev/<PROJECT_ID>/support-hub-apps/backend-api:v1 .
docker push asia-south1-docker.pkg.dev/<PROJECT_ID>/support-hub-apps/backend-api:v1
```
The image tag is hardcoded to `:v1` in `deployment/modules/compute/cloud_run.tf`. Terraform will not detect a new image push under the same tag — after pushing, force a new revision with `gcloud run deploy support-hub-backend-api --image ...` or bump the tag in `cloud_run.tf` and re-apply.

### Terraform (from `deployment/`)
```bash
cd deployment
terraform init
terraform plan
terraform apply
```
`project_id` and `region` come from `deployment/terraform.tfvars` (currently `confident-abode-496716-f3` / `asia-south1`). There's no separate dev/prod workspace — this is a single environment.

**Before running `terraform apply`/`destroy`, confirm with the user first** — this modifies real GCP infrastructure (Cloud SQL, Redis, load balancer, etc.), some of which is costly or slow to recreate.

## Architecture

### Infrastructure module graph (`deployment/main.tf`)
```
network  → vpc + 2 subnets (app, db) + router/NAT
iam      → cloudrun_sa (Vertex AI user, Cloud SQL client + instanceUser), cloudbuild_sa
database → Cloud SQL Postgres (private IP only, IAM DB auth), Memorystore Redis, Firestore Native
           (depends on network + iam; needs PSA peering — see psa.tf — before the SQL instance)
compute  → VPC Access Connector + Cloud Run service (backend-api) + Artifact Registry repo
frontend_edge → GCS static bucket + serverless NEG + Cloud Armor WAF + global HTTP LB
```
`frontend_edge` references the Cloud Run service by a hardcoded name string (`"support-hub-backend-api"`), not a `module.compute` output — there is no explicit Terraform dependency edge between `compute` and `frontend_edge`, only an implicit naming contract. Keep the service name in sync manually if it's ever renamed.

### Request path
Browser → global external HTTP load balancer (`frontend_edge`) → URL map routes `/api/*` and `/health` to the Cloud Run backend via a serverless NEG; everything else falls through to the GCS backend bucket (CDN-enabled static frontend). Cloud Armor WAF policy in front of the API backend blocks SQLi/XSS patterns and rate-limits at 100 req/min/IP.

Cloud Run itself is set to `INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER`, so it's only reachable through this LB (plus a `roles/run.invoker` grant to `allUsers`, meaning auth is enforced by network ingress, not IAM).

### Networking
Custom VPC (`app-vpc`) with separate `app` and `db` subnets. Cloud Run reaches the VPC through a Serverless VPC Access connector (`compute/vpc_connector.tf`) with `egress = PRIVATE_RANGES_ONLY`. Cloud SQL and Redis are only reachable over private IP; Cloud SQL additionally requires the Private Service Access peering set up in `database/psa.tf` to exist first (`depends_on` in `cloud_sql.tf`).

### Backend service
`backend/app/main.py` exposes:
- `GET /health`
- `POST /api/tickets/analyze` — delegates to `analyze_ticket_with_gemini` (`app/ai_service.py`), which calls Vertex AI's `gemini-2.5-flash` and parses the response as JSON (category/sentiment/priority/summary).
- `GET /api/test-connections` — ad-hoc connectivity check for Redis, Cloud SQL, and Firestore; reads `REDIS_HOST`/`REDIS_AUTH`/`DB_HOST`/`DB_PASSWORD` env vars but the Cloud Run service definition (`compute/cloud_run.tf`) currently only injects `PROJECT_ID`/`REGION` — those envs aren't wired up. The Postgres check is also stale: it does password auth via `psycopg2.connect(password=...)`, but the DB user is now IAM-authenticated (see below) and has no password — this check needs to be rewritten to fetch an IAM access token (e.g. via `google.auth` + `enable_iam_auth` on the connector) before it will work. The Firestore client there also uses a hardcoded project ID rather than the `PROJECT_ID` env var used elsewhere in the file.

### Database authentication
There is no DB password anywhere in this stack. `database/cloud_sql.tf` turns on the `cloudsql.iam_authentication` database flag and creates a `google_sql_user` of type `CLOUD_IAM_SERVICE_ACCOUNT` bound to the Cloud Run service account's email — `iam/main.tf` grants that SA `roles/cloudsql.client` and `roles/cloudsql.instanceUser`. Any code connecting to Postgres must authenticate as that service account (e.g. via the Cloud SQL Auth Proxy/connector with IAM auth enabled, or a short-lived OAuth token used as the "password"), not a static credential.

## Working in this repo

- `deployment/*.tfstate*` and `deployment/.terraform/` contain live infra state; `.gitignore` already excludes `*.tfstate*`, `.terraform/`, `*.tfplan`, and `*.tfvars` — don't remove those entries or force-add these files.
- `deployment/phase*.tfplan` are saved plan files from prior incremental applies (network+iam, then database, then compute, then frontend_edge) — useful for understanding build order, not meant to be re-applied blindly since infra has since drifted from them (they predate the move to IAM DB auth, so they still reference a `secrets` module/password flow that no longer exists in the code).
- This is cost-constrained "dev" infra by design: Cloud Run scales to zero, Cloud SQL is `db-f1-micro`/`ZONAL` with backups disabled, `deletion_protection = false`. Don't "harden" these defaults (backups, HA, deletion protection) without checking with the user first, since it's intentionally a low-cost sandbox.
