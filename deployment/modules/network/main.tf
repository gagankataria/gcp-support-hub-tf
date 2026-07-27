# Custom VPC
resource "google_compute_network" "vpc" {
  name                    = "app-vpc"
  auto_create_subnetworks = false
}

# Application Subnet (Cloud Run / GKE)
resource "google_compute_subnetwork" "app_subnet" {
  name          = "asia-south1-app-subnet"
  ip_cidr_range = "10.0.1.0/24"
  region        = var.region
  network       = google_compute_network.vpc.id
  private_ip_google_access = true
}

# Database Subnet (Cloud SQL / Redis)
resource "google_compute_subnetwork" "db_subnet" {
  name          = "asia-south1-db-subnet"
  ip_cidr_range = "10.0.2.0/24"
  region        = var.region
  network       = google_compute_network.vpc.id
  private_ip_google_access = true
}

# Cloud Router (Required for NAT)
resource "google_compute_router" "router" {
  name    = "vpc-router"
  region  = var.region
  network = google_compute_network.vpc.id
}

# Cloud NAT (For private instance outbound access)
resource "google_compute_router_nat" "nat" {
  name                               = "vpc-nat"
  router                             = google_compute_router.router.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}
# gcp-support-hub-tf/main.tf