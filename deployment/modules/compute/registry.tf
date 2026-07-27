resource "google_artifact_registry_repository" "backend_repo" {
  location      = var.region
  repository_id = "support-hub-apps"
  description   = "Docker repository for support hub backend microservices"
  format        = "DOCKER"
}