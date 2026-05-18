resource "scalingo_domain" "this" {
  for_each = toset(var.domains)

  app                 = scalingo_app.this.id
  common_name         = each.value
  letsencrypt_enabled = true
  canonical           = false
}
