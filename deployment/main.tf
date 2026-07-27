# gcp-support-hub-tf/main.tf
terraform {
  required_version = ">= 1.5.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# --- Module Calls ---

module "network" {
  source     = "./modules/network"
  project_id = var.project_id
  region     = var.region
}

module "iam" {
  source     = "./modules/iam"
  project_id = var.project_id
}

module "database" {
  source            = "./modules/database"
  project_id        = var.project_id
  region            = var.region
  vpc_id            = module.network.vpc_id
  vpc_name          = module.network.vpc_name
  cloudrun_sa_email = module.iam.cloudrun_sa_email

  depends_on = [module.network, module.iam]
}

module "compute" {
  source                = "./modules/compute"
  project_id            = var.project_id
  region                = var.region
  vpc_name              = module.network.vpc_name
  service_account_email = module.iam.cloudrun_sa_email

  depends_on = [
    module.network,
    module.iam,
    google_project_service.run_api,
    google_project_service.artifactregistry_api,
    google_project_service.vpcaccess_api,
    google_project_service.aiplatform_api
  ]
}

module "frontend_edge" {
  source                 = "./modules/frontend_edge"
  project_id             = var.project_id
  region                 = var.region
  cloud_run_service_name = "support-hub-backend-api"
}