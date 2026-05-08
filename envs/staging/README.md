# Environnement `staging`

Cible : app Scalingo `nitrates-staging` (region `osc-fr1`, projet `incubateur-agriculture/nitrates`).

URL publique : https://nitrates-staging.osc-fr1.scalingo.io (lockdown actif, redirige vers login admin pour les anonymes).

## Quickstart

Depuis ce dossier, machine deja setup (cf. [`../../docs/setup-local.md`](../../docs/setup-local.md)) :

```bash
# Voir le diff entre Tofu et la realite Scalingo
tofu plan

# Pousser un changement
tofu apply

# Editer un secret
sops secrets.enc.yaml
tofu apply

# Recuperer l'URL git pour push code
tofu output -raw git_url
```

## Que controle ce dossier

- L'app Scalingo `nitrates-staging` (existence, stack `scalingo-24`, force_https, project_id, etc.)
- L'addon PostgreSQL (plan : `starter-4096`)
- Les env vars Django (production settings, S3 noop, lockdown, secrets via SOPS)
- Le ratachement au projet Scalingo `incubateur-agriculture/nitrates`

## Que ce dossier ne controle PAS

- Les container_types (`web`, `worker`) : geres par Scalingo via le `Procfile` du repo applicatif. Voir variable `manage_containers` dans le module pour reprendre le controle si besoin.
- Le code applicatif lui-meme : `git push scalingo` depuis le worktree `~/Data/betagouv/deploy/envergo-nitrates`.
- Les imports SIG : laneces par `bin/post_deploy.sh` au deploy (departments) ou en manuel (ZV nitrates). Voir runbook.

## Workflow type

### Modification d'env var non sensible

1. Edit `main.tf` (les valeurs en dur dans `local.env_vars`)
2. `tofu plan` (verifier le diff)
3. `tofu apply`

### Modification d'un secret

1. `sops secrets.enc.yaml` ouvre l'editeur
2. Modifier la valeur, sauvegarder
3. `tofu plan` (le diff montrera `(sensitive value)` change)
4. `tofu apply`

### Deploy d'un nouveau code applicatif

Pas dans ce dossier : direction `~/Data/betagouv/deploy/envergo-nitrates`, puis `git push scalingo deploy/staging:master`. Voir [`../../docs/runbook.md`](../../docs/runbook.md).

### Imports SIG manuels (ZV nitrates)

Voir section "Imports SIG > ZV nitrates (manuel staging)" dans le runbook.

## Outputs

```bash
tofu output app_url       # https://nitrates-staging.osc-fr1.scalingo.io
tofu output -raw git_url  # git@ssh.osc-fr1.scalingo.com:nitrates-staging.git (sensitive, pas affiche par defaut)
```

## Etat actuel des toggles

| Variable | Valeur | Effet |
|---|---|---|
| `SKIP_NITRATES_ZV_IMPORT` | `1` | Auto-import ZV depuis Sandre **off** (Sandre instable). Import manuel via `--file` (cf. runbook). |
| (pas de SKIP departments) | — | Auto-import departments depuis IGN data.geopf.fr **on**, .7z 250 Mo, decompresse via py7zr. |
| `DJANGO_LOCKDOWN_BEHIND_LOGIN` | `True` | Toute requete anonyme redirige vers `/<ADMIN_URL>/login/`. A repasser a `False` pour ouverture publique. |
| Postgres plan | `starter-4096` | Pour absorber `ST_SimplifyPreserveTopology` runtime sans OOM. Re-downsizable a `512` quand simplification materialisee cote DB. |

## Etat passephrase / cle

| Quoi | Comment recuperer |
|---|---|
| Privkey age (decryption secrets) | `~/.config/sops/age/keys.txt` (locale) |
| Passphrase state Tofu | `$TF_VAR_encryption_passphrase` (depuis `~/.config/zsh/secrets.zsh`) |
| Token API Scalingo | `$SCALINGO_API_TOKEN` (idem) |

Tous chargees automatiquement si shell ouvert apres setup. Sinon `source ~/.zshrc`.
