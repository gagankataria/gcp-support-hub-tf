# Cloud SQL Instance
resource "google_sql_database_instance" "postgres" {
  name             = "support-hub-db-instance"
  database_version = "POSTGRES_15"
  region           = var.region

  # Ensure DB isn't created before PSA peering is established
  depends_on = [google_service_networking_connection.private_vpc_connection]

  settings {
    tier              = "db-f1-micro" # Minimum cost tier for dev/testing
    availability_type = "ZONAL"       # Single-zone for cost control
    disk_size         = 10            # 10 GB storage
    disk_type         = "PD_HDD"

    ip_configuration {
      ipv4_enabled    = false # Block all public internet access
      private_network = var.vpc_id
    }

    backup_configuration {
      enabled = false # Disable automated backups for dev workspace
    }

    database_flags {
      name  = "cloudsql.iam_authentication"
      value = "on"
    }
  }

  deletion_protection = false # Allows easy teardown during learning
}

# Default Database Creation
resource "google_sql_database" "default_db" {
  name     = "support_hub_db"
  instance = google_sql_database_instance.postgres.name
}

# IAM-authenticated DB user for the Cloud Run backend (no password to manage/store)
# Postgres IAM usernames are capped at 63 bytes; the full SA email overflows that,
# so the ".gserviceaccount.com" suffix is dropped here to match the username Cloud
# SQL's IAM auth proxy derives automatically at connection time.
resource "google_sql_user" "cloudrun_iam_user" {
  name     = trimsuffix(var.cloudrun_sa_email, ".gserviceaccount.com")
  instance = google_sql_database_instance.postgres.name
  type     = "CLOUD_IAM_SERVICE_ACCOUNT"
}