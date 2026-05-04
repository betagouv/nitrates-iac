# Module `scalingo-app`

Module reutilisable qui provisionne sur Scalingo :

- une application
- un addon PostgreSQL
- les variables d'environnement (sensibles ou non)
- les container types `web` et `worker` (le worker est par defaut a 0 instance)
- les domaines custom (optionnels)

Le module ne pousse pas de code applicatif. Le deploy du code se fait separement via `git push` vers le remote git Scalingo (`output git_url`).

## Variables

| Variable | Type | Default | Description |
|---|---|---|---|
| `app_name` | string | — | Nom de l'app Scalingo (ex: `nitrates-staging`). |
| `stack` | string | `scalingo-24` | Slug de la stack Scalingo. |
| `force_https` | bool | `true` | Redirection HTTPS au reverse proxy. |
| `sticky_session` | bool | `false` | Sticky sessions sur le LB. |
| `router_logs` | bool | `true` | Logs du router Scalingo. |
| `postgresql_plan` | string | `postgresql-starter-512` | Plan addon Postgres. |
| `web_size` | string | `S` | Taille des dynos web. |
| `web_amount` | number | `1` | Nombre de dynos web. |
| `worker_size` | string | `S` | Taille des dynos worker. |
| `worker_amount` | number | `0` | Nombre de dynos worker (0 = pas provisionne). |
| `env_vars` | map(string) | `{}` | Env vars non sensibles. |
| `sensitive_env_vars` | map(string) | `{}` | Env vars sensibles (depuis SOPS). |
| `domains` | list(string) | `[]` | Domaines custom. |

## Outputs

| Output | Description |
|---|---|
| `app_id` | ID Scalingo de l'app. |
| `app_name` | Nom de l'app. |
| `app_url` | URL publique HTTPS. |
| `git_url` | URL git pour push du code. |
| `postgresql_addon_id` | ID de l'addon Postgres. |
| `postgresql_resource_id` | Resource ID lisible de l'addon. |

## Exemple d'utilisation

```hcl
module "nitrates_staging" {
  source = "../../modules/scalingo-app"

  app_name        = "nitrates-staging"
  postgresql_plan = "postgresql-starter-512"
  web_amount      = 1
  worker_amount   = 0

  env_vars = {
    DJANGO_SETTINGS_MODULE = "config.settings.production"
    ENV_NAME               = "staging"
  }

  sensitive_env_vars = {
    DJANGO_SECRET_KEY = data.sops_file.secrets.data["django_secret_key"]
  }
}
```

## Notes

- Le provider Scalingo est configure au niveau de l'appel (env staging/prod), pas dans le module.
- Le worker Celery n'est pas necessaire pour nitrates : `worker_amount = 0` par defaut.
- Les variables d'env sont mergees (sensible + non sensible) avant d'etre passees a Scalingo.
- Le `force_https = true` fonctionne aussi sur l'URL Scalingo par defaut (`*.osc-fr1.scalingo.io`), grace au cert wildcard.
