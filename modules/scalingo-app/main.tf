data "scalingo_stack" "this" {
  name = var.stack
}

resource "scalingo_app" "this" {
  name           = var.app_name
  project_id     = var.project_id
  stack_id       = data.scalingo_stack.this.id
  force_https    = var.force_https
  sticky_session = var.sticky_session
  router_logs    = var.router_logs

  environment = merge(var.env_vars, var.sensitive_env_vars)
}

resource "scalingo_addon" "postgresql" {
  app         = scalingo_app.this.name
  provider_id = "postgresql"
  plan        = var.postgresql_plan
}
