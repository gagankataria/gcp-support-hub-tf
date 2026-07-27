resource "google_cloud_run_v2_service" "backend_api" {
  name     = "support-hub-backend-api"
  location = var.region
  ingress  = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"

  template {
    service_account = var.service_account_email

    vpc_access {
      connector = google_vpc_access_connector.connector.id
      egress    = "PRIVATE_RANGES_ONLY"
    }

    scaling {
      max_instance_count = 3 # Cost cap for dev environment
      min_instance_count = 0
    }

    containers {
      image = "asia-south1-docker.pkg.dev/${var.project_id}/support-hub-apps/backend-api:v1"

      env {
        name  = "PROJECT_ID"
        value = var.project_id
      }
      env {
        name  = "REGION"
        value = var.region
      }

      resources {
        limits = {
          cpu    = "1000m"
          memory = "512Mi"
        }
      }
    }
  }
}

# Allow unauthenticated public access for testing (secured behind Load Balancer/WAF in Phase 4)
resource "google_cloud_run_v2_service_iam_member" "public_access" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.backend_api.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}