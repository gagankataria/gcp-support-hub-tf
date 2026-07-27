# Backend Service Account (Cloud Run)
resource "google_service_account" "cloudrun_sa" {
  account_id   = "sa-cloudrun-backend"
  display_name = "Cloud Run Backend Execution SA"
}

# CI/CD Service Account (Cloud Build)
resource "google_service_account" "cloudbuild_sa" {
  account_id   = "sa-cloudbuild-cicd"
  display_name = "Cloud Build Pipeline SA"
}

# Assign Vertex AI User role to Cloud Run SA
resource "google_project_iam_member" "cloudrun_vertex" {
  project = var.project_id
  role    = "roles/aiplatform.user"
  member  = "serviceAccount:${google_service_account.cloudrun_sa.email}"
}

# Allow Cloud Run SA to open connections to Cloud SQL (via connector/proxy)
resource "google_project_iam_member" "cloudrun_sql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.cloudrun_sa.email}"
}

# Allow Cloud Run SA to authenticate to Cloud SQL as an IAM database user (no password)
resource "google_project_iam_member" "cloudrun_sql_iam_user" {
  project = var.project_id
  role    = "roles/cloudsql.instanceUser"
  member  = "serviceAccount:${google_service_account.cloudrun_sa.email}"
}