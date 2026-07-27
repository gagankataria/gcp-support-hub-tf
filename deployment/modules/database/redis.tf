resource "google_redis_instance" "cache" {
  name               = "support-hub-cache"
  tier               = "BASIC" # Standalone instance without replication
  memory_size_gb     = 1
  region             = var.region
  authorized_network = var.vpc_id

  # Enable auth for Redis access
  auth_enabled = true

  redis_version = "REDIS_7_0"
  display_name  = "Support Hub Redis Caching Layer"
}