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
    # Cellar (Clever Cloud) S3-compatible. Endpoint + credentials dans
    # secrets.tf via sops. Bucket et region ici (pas des secrets).
    # NOTE MVP2 : 1 seul bucket pour staging tant que la prod n'existe pas.
    # Quand prod : demander a Denis un 2e bucket `bucket-nitrates-prod`
    # (envergo hardcode `location = "media"` dans MediaRootS3Boto3Storage
    # donc 1 bucket partage staging+prod collisionnerait sous media/).
    DJANGO_AWS_STORAGE_BUCKET_NAME  = "bucket-nitrates"
    DJANGO_AWS_UPLOAD_BUCKET_NAME   = "bucket-nitrates"
    DJANGO_AWS_S3_REGION_NAME       = "us-east-1"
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

    # Lockdown staging : tant qu'on n'ouvre pas le simulateur au public,
    # toute requete anonyme est redirigee vers le login Django admin.
    # A repasser a "False" le jour de la mise en ligne publique.
    DJANGO_LOCKDOWN_BEHIND_LOGIN    = "True"

    # Workers gunicorn. Lu par bin/start_web.sh.
    # Container M (512 MiB RAM) : ~314 MiB par worker au preload, donc 2 max.
    # Ajuster a la hausse si on passe sur un container plus gros.
    WEB_CONCURRENCY                 = "2"

    # Affiche les panneaux de debug (resolution catalogue, chemin parcouru)
    # dans le simulateur. Active en staging pour permettre aux intras de
    # diagnostiquer les resultats. A repasser a "False" en production.
    DJANGO_NITRATES_FORM_DEBUG_PANELS = "True"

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
  # postgresql-starter-2048 (2 GiB RAM PG) : DB nitrates = 169 MB de donnees,
  # largement sous 1 GB. shared_buffers ~512 MB suffit. Si import ZV Sandre
  # OOM par manque de maintenance_work_mem, remonter a 4096.
  postgresql_plan = "postgresql-starter-2048"

  # web_size M (512 MiB RAM) : empreinte Django nitrates apres lazy-load
  # (~495 MiB en pic charge legere). Container S (256 MiB) insuffisant.
  # Reconcilier le drift avec ce qui tourne reellement sur Scalingo.
  web_size          = "M"
  web_amount        = 1
  worker_amount     = 0
  manage_containers = true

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
