# modules/iam/outputs.tf

output "cloudrun_sa_email" {
  value       = google_service_account.cloudrun_sa.email
  description = "The email address of the Cloud Run backend service account"
}