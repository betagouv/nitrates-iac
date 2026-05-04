resource "scalingo_container_type" "web" {
  count = var.manage_containers ? 1 : 0

  app    = scalingo_app.this.name
  name   = "web"
  amount = var.web_amount
  size   = var.web_size

  depends_on = [scalingo_addon.postgresql]
}

resource "scalingo_container_type" "worker" {
  count = var.manage_containers ? 1 : 0

  app    = scalingo_app.this.name
  name   = "worker"
  amount = var.worker_amount
  size   = var.worker_size

  depends_on = [scalingo_addon.postgresql]
}
