data "sops_file" "secrets" {
  source_file = "${path.module}/secrets.enc.yaml"
}

locals {
  sensitive_env_vars = {
    DJANGO_SECRET_KEY    = data.sops_file.secrets.data["django_secret_key"]
    DJANGO_HASH_SALT_KEY = data.sops_file.secrets.data["django_hash_salt_key"]
    DJANGO_ADMIN_URL     = data.sops_file.secrets.data["django_admin_url"]

    # ProConnect (SSO admin nitrates). Le domaine n'est pas un secret au
    # sens strict mais on le range avec les autres pour eviter un hardcode
    # dans main.tf et faciliter la bascule integration -> prod. Domaines :
    #   integration internet : fca.integ01.dev-agentconnect.fr
    #   production internet  : auth.agentconnect.gouv.fr
    PROCONNECT_CLIENT_ID     = data.sops_file.secrets.data["proconnect_client_id"]
    PROCONNECT_CLIENT_SECRET = data.sops_file.secrets.data["proconnect_client_secret"]
    PROCONNECT_DOMAIN        = data.sops_file.secrets.data["proconnect_domain"]
  }
}
