provider "scalingo" {
  region = "osc-fr1"
}

locals {
  env_vars = {
    DJANGO_SETTINGS_MODULE          = "config.settings.production"
    DJANGO_ALLOWED_HOSTS            = "nitrates-staging.osc-fr1.scalingo.io"
    DJANGO_ENVERGO_NITRATES_DOMAIN  = "nitrates-staging.osc-fr1.scalingo.io"
    DJANGO_CACHE_BACKEND            = "django.core.cache.backends.locmem.LocMemCache"
    DJANGO_CACHE_LOCATION           = "nitrates-staging-cache"
    DJANGO_ADMIN_OTP_REQUIRED       = "False"
    ENV_NAME                        = "staging"
    COMPRESS_ENABLED                = "False"
    DISABLE_COLLECTSTATIC           = "1"
    NPM_NO_BUILD                    = "true"
    DJANGO_AWS_S3_ENDPOINT_URL      = "https://noop.invalid"
    DJANGO_AWS_ACCESS_KEY_ID        = "noop"
    DJANGO_AWS_SECRET_ACCESS_KEY    = "noop"
    DJANGO_AWS_STORAGE_BUCKET_NAME  = "noop"
    DJANGO_AWS_UPLOAD_BUCKET_NAME   = "noop"
    DJANGO_AWS_S3_REGION_NAME       = "fr-par"
    SENDINBLUE_API_KEY              = "noop"
    SENDINBLUE_WEBHOOK_SECRET       = "noop"
    SENTRY_DSN                      = "https://0@0.ingest.sentry.io/0"
    SENTRY_KEY                      = "noop"
    DJANGO_CELERY_BROKER_URL        = "memory://"

    # Sandre durablement indisponible au 2026-05-07 (HTTP 400, "No space
    # left on device" cote serveur Sandre). On skippe l'import auto, a
    # relancer manuellement via scalingo run --file. A repasser a "0"
    # quand Sandre est revenu.
    SKIP_NITRATES_ZV_IMPORT         = "1"

    # IGN ADMIN EXPRESS distribue en .7z (236 Mo metropole), notre commande
    # ne sait que .zip. Tant qu'on n'a pas de mirror .zip, skip auto et
    # import manuel via fichier local. A repasser a "0" + set
    # DJANGO_NITRATES_DEPARTMENTS_URL quand un mirror .zip existe.
    SKIP_NITRATES_DEPARTMENTS_IMPORT = "1"

    # Lockdown staging : tant qu'on n'ouvre pas le simulateur au public,
    # toute requete anonyme est redirigee vers le login Django admin.
    # A repasser a "False" le jour de la mise en ligne publique.
    DJANGO_LOCKDOWN_BEHIND_LOGIN    = "True"

    # GDAL installe via Aptfile (gdal-bin + libgdal-dev) sur scalingo-24.
    # Ces vars rendent les libs apt visibles depuis le runtime Python/Django.
    # Cf. https://doc.scalingo.com/platform/app/app-with-gdal
    PYTHONPATH                      = "/app/.apt/usr/lib/python3/dist-packages/"
    LD_LIBRARY_PATH                 = "/app/.apt/usr/lib/x86_64-linux-gnu/blas/:/app/.apt/usr/lib/x86_64-linux-gnu/lapack/"
    PROJ_LIB                        = "/app/.apt/usr/share/proj"
  }
}

module "nitrates_staging" {
  source = "../../modules/scalingo-app"

  app_name        = "nitrates-staging"
  project_id      = "prj-b0e875d3-5bfb-4a5d-8f0f-da5ea321a588" # incubateur-agriculture/nitrates (Min. Agriculture, ne PAS changer)
  stack           = "scalingo-24"
  force_https     = true
  postgresql_plan = "postgresql-starter-4096"
  web_size        = "S"
  web_amount      = 1
  worker_amount   = 0

  env_vars           = local.env_vars
  sensitive_env_vars = local.sensitive_env_vars
}

output "app_url" {
  value = module.nitrates_staging.app_url
}

output "git_url" {
  value     = module.nitrates_staging.git_url
  sensitive = true
}
