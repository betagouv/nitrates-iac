variable "app_name" {
  description = "Nom de l'application Scalingo (ex: nitrates-staging, nitrates-prod)."
  type        = string
}

variable "project_id" {
  description = "ID du projet Scalingo auquel rattacher l'app (preserve le rattachement billing/permissions)."
  type        = string
}

variable "stack" {
  description = "Stack Scalingo (scalingo-22, scalingo-24)."
  type        = string
  default     = "scalingo-24"
}

variable "force_https" {
  description = "Redirection HTTPS forcee au niveau du reverse proxy Scalingo."
  type        = bool
  default     = true
}

variable "sticky_session" {
  description = "Sticky sessions sur le load balancer."
  type        = bool
  default     = false
}

variable "router_logs" {
  description = "Activer les logs du router Scalingo."
  type        = bool
  default     = true
}

variable "postgresql_plan" {
  description = "Plan addon PostgreSQL Scalingo (ex: postgresql-starter-512, -1024, ...)."
  type        = string
  default     = "postgresql-starter-512"
}

variable "web_size" {
  description = "Taille des dynos web (S, M, L, XL, ...)."
  type        = string
  default     = "S"
}

variable "web_amount" {
  description = "Nombre de dynos web."
  type        = number
  default     = 1
}

variable "worker_size" {
  description = "Taille des dynos worker."
  type        = string
  default     = "S"
}

variable "worker_amount" {
  description = "Nombre de dynos worker. Mettre 0 pour ne pas provisionner de worker (cas nitrates: pas de Celery)."
  type        = number
  default     = 0
}

variable "manage_containers" {
  description = "Si true, Tofu gere les container_types (web, worker). A laisser false avant le premier deploy (les containers n'existent pas encore cote Scalingo). Apres le premier git push scalingo, importer les containers et passer a true."
  type        = bool
  default     = false
}

variable "env_vars" {
  description = "Variables d'environnement non sensibles a injecter dans l'app."
  type        = map(string)
  default     = {}
}

variable "sensitive_env_vars" {
  description = "Variables d'environnement sensibles (depuis SOPS). Memes effets que env_vars cote Scalingo, separees pour la lisibilite Tofu."
  type        = map(string)
  default     = {}
  sensitive   = true
}

variable "domains" {
  description = "Domaines custom a attacher a l'app (ex: nitrates-staging.beta.gouv.fr)."
  type        = list(string)
  default     = []
}
