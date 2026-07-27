output "load_balancer_ip" {
  value       = module.frontend_edge.load_balancer_ip
  description = "Public Load Balancer IP Address"
}