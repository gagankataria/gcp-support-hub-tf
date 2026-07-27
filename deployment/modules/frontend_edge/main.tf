# Storage Bucket for Static Frontend
resource "google_storage_bucket" "frontend_bucket" {
  name                        = "support-hub-frontend-${var.project_id}"
  location                    = var.region
  force_destroy               = true
  uniform_bucket_level_access = true

  website {
    main_page_suffix = "index.html"
    not_found_page   = "index.html"
  }
}

resource "google_storage_bucket_iam_member" "frontend_public" {
  bucket = google_storage_bucket.frontend_bucket.name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}

resource "google_storage_bucket_object" "frontend_index" {
  name         = "index.html"
  bucket       = google_storage_bucket.frontend_bucket.name
  source       = "${path.root}/../frontend/index.html"
  content_type = "text/html"
}

# Serverless NEG pointing to Cloud Run
resource "google_compute_region_network_endpoint_group" "serverless_neg" {
  name                  = "support-hub-serverless-neg"
  network_endpoint_type = "SERVERLESS"
  region                = var.region

  cloud_run {
    service = var.cloud_run_service_name
  }
}

# Cloud Armor WAF Policy
resource "google_compute_security_policy" "waf_policy" {
  name        = "support-hub-waf-policy"
  description = "Cloud Armor WAF policy protecting Support Hub API"

  # Without this, json_parsing defaults to DISABLED and the preconfigured
  # sqli/xss rules evaluate the raw JSON body as unstructured text, so the
  # request's own {, ", : syntax trips false-positive SQLi/XSS blocks on
  # every application/json POST (e.g. /api/tickets/analyze).
  advanced_options_config {
    json_parsing = "STANDARD"
  }

  rule {
    action   = "allow"
    priority = "2147483647"
    match {
      versioned_expr = "SRC_IPS_V1"
      config { src_ip_ranges = ["*"] }
    }
    description = "Default rule"
  }

  rule {
    action   = "deny(403)"
    priority = "1000"
    match {
      expr { expression = "evaluatePreconfiguredExpr('sqli-v33-stable')" }
    }
    description = "SQLi Protection"
  }

  rule {
    action   = "deny(403)"
    priority = "1001"
    match {
      expr { expression = "evaluatePreconfiguredExpr('xss-v33-stable')" }
    }
    description = "XSS Protection"
  }

  rule {
    action   = "rate_based_ban"
    priority = "2000"
    match {
      versioned_expr = "SRC_IPS_V1"
      config { src_ip_ranges = ["*"] }
    }
    rate_limit_options {
      conform_action = "allow"
      exceed_action  = "deny(429)"
      enforce_on_key = "IP"
      rate_limit_threshold {
        count        = 100
        interval_sec = 60
      }
      ban_duration_sec = 300
    }
    description = "Rate Limiting"
  }
}

# Backend Service for API
resource "google_compute_backend_service" "api_backend" {
  name                  = "support-hub-api-backend"
  protocol              = "HTTP"
  port_name             = "http"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  security_policy       = google_compute_security_policy.waf_policy.id

  backend {
    group = google_compute_region_network_endpoint_group.serverless_neg.id
  }
}

# Backend Bucket for CDN Frontend
resource "google_compute_backend_bucket" "frontend_backend" {
  name        = "support-hub-frontend-backend"
  bucket_name = google_storage_bucket.frontend_bucket.name
  enable_cdn  = true
}

# URL Map & Path Routing
resource "google_compute_url_map" "lb_url_map" {
  name            = "support-hub-global-lb"
  default_service = google_compute_backend_bucket.frontend_backend.id

  host_rule {
    hosts        = ["*"]
    path_matcher = "allpaths"
  }

  path_matcher {
    name            = "allpaths"
    default_service = google_compute_backend_bucket.frontend_backend.id

    path_rule {
      paths   = ["/api/*", "/health"]
      service = google_compute_backend_service.api_backend.id
    }
  }
}

# Public IP Address for Load Balancer
resource "google_compute_global_address" "lb_ip" {
  name = "support-hub-lb-ip"
}

# HTTP Proxy & Forwarding Rule
resource "google_compute_target_http_proxy" "http_proxy" {
  name    = "support-hub-http-proxy"
  url_map = google_compute_url_map.lb_url_map.id
}

resource "google_compute_global_forwarding_rule" "forwarding_rule" {
  name                  = "support-hub-http-forwarding-rule"
  ip_protocol           = "TCP"
  port_range            = "80"
  target                = google_compute_target_http_proxy.http_proxy.id
  ip_address            = google_compute_global_address.lb_ip.id
  load_balancing_scheme = "EXTERNAL_MANAGED"
}