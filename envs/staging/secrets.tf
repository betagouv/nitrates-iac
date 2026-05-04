data "sops_file" "secrets" {
  source_file = "${path.module}/secrets.enc.yaml"
}

locals {
  sensitive_env_vars = {
    DJANGO_SECRET_KEY    = data.sops_file.secrets.data["django_secret_key"]
    DJANGO_HASH_SALT_KEY = data.sops_file.secrets.data["django_hash_salt_key"]
    DJANGO_ADMIN_URL     = data.sops_file.secrets.data["django_admin_url"]
  }
}
