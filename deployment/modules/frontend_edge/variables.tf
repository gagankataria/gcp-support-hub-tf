variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "region" {
  type        = string
  description = "Primary GCP Region"
}

variable "cloud_run_service_name" {
  type        = string
  description = "Target Cloud Run Service Name"
  default     = "support-hub-backend-api"
}