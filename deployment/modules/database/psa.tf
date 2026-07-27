# Allocate a private IP range for Google Managed Services
resource "google_compute_global_address" "private_ip_alloc" {
  name          = "google-managed-services-ip"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = var.vpc_id
}

# Establish Private Service Connection (VPC Peering to Service Networking)
resource "google_service_networking_connection" "private_vpc_connection" {
  network                 = var.vpc_id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_ip_alloc.name]
}