output "app_id" {
  description = "ID Scalingo de l'application."
  value       = scalingo_app.this.id
}

output "app_name" {
  description = "Nom de l'application."
  value       = scalingo_app.this.name
}

output "app_url" {
  description = "URL HTTPS publique de l'application (sous-domaine Scalingo par defaut)."
  value       = scalingo_app.this.url
}

output "git_url" {
  description = "URL git pour deployer le code (git remote add scalingo <url>)."
  value       = scalingo_app.this.git_url
}

output "postgresql_addon_id" {
  description = "ID de l'addon PostgreSQL provisionne."
  value       = scalingo_addon.postgresql.id
}

output "postgresql_resource_id" {
  description = "Resource ID lisible de l'addon PostgreSQL."
  value       = scalingo_addon.postgresql.resource_id
}
