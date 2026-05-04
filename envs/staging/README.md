# Environnement `staging`

Cible : app Scalingo `nitrates-staging` (region `osc-fr1`, projet `incubateur-agriculture/nitrates`).

## Premier setup (machine vierge)

Voir [setup-local](../../docs/setup-local.md) pour la generation des cles et secrets.

Une fois `tofu init` reussi et secrets chiffres :

```bash
cd envs/staging

# 1. Importer l'app et l'addon Postgres existants (crees a la main avant Tofu)
tofu import 'module.nitrates_staging.scalingo_app.this' nitrates-staging
tofu import 'module.nitrates_staging.scalingo_addon.postgresql' \
  'nitrates-staging:ad-67f1d846-0336-4197-a751-48c3f454d1e9'

# Note: les container_types (web, worker) ne sont pas encore crees cote Scalingo
# tant que l'app n'a pas recu son premier deploy. Voir section "Phase 2" plus bas.

# 2. Verifier le diff (downsize Postgres 4096 -> 512, ajout env vars)
tofu plan

# 3. Apply (si plan OK)
tofu apply

# 4. Recuperer l'URL git pour deployer le code applicatif
tofu output -raw git_url
```

## Phase 2 : premier deploy du code applicatif

```bash
cd ~/Data/betagouv/deploy/envergo-nitrates

# Une seule fois : ajouter le remote
git remote add scalingo "$(cd ~/Data/betagouv/dev/nitrates-iac/envs/staging && tofu output -raw git_url)"

# Push (declenche build + post_deploy.sh => migrate)
git push scalingo deploy/staging:master

# Surveiller
scalingo --app nitrates-staging logs --follow
```

A ce stade Scalingo cree automatiquement :
- container_type `web` × 1 (taille S par defaut)
- container_type `worker` × 1 (taille S par defaut) **<-- on n'en veut pas**

## Phase 3 : reprise du controle Tofu sur les containers

```bash
# 1. Scaler le worker a 0 (on n'en a pas besoin pour nitrates)
scalingo --app nitrates-staging scale worker:0

# 2. Editer envs/staging/main.tf pour passer manage_containers = true
#    (cf. exemple plus bas)

# 3. Importer les container_types existants
cd ~/Data/betagouv/dev/nitrates-iac/envs/staging
tofu import 'module.nitrates_staging.scalingo_container_type.web[0]'    'nitrates-staging:web'
tofu import 'module.nitrates_staging.scalingo_container_type.worker[0]' 'nitrates-staging:worker'

# 4. Verifier le diff (Tofu ne doit rien vouloir changer si web=S/1 et worker=S/0)
tofu plan
tofu apply
```

Diff dans `main.tf` :
```hcl
module "nitrates_staging" {
  ...
  manage_containers = true   # <-- ajouter cette ligne
}
```

## Utilisation quotidienne

```bash
tofu plan
tofu apply
```

Les variables d'env (`SCALINGO_API_TOKEN`, `SCALINGO_REGION`, `TF_VAR_encryption_passphrase`, `SOPS_AGE_KEY_FILE`) sont supposees deja exportees dans `~/.config/zsh/secrets.zsh`.

## Editer les secrets

```bash
sops secrets.enc.yaml
# (modifie, sauvegarde, le fichier reste chiffre)
git add secrets.enc.yaml
tofu apply  # pousse les nouveaux secrets vers Scalingo
```

## Outputs apres apply

```bash
tofu output app_url       # https://nitrates-staging.osc-fr1.scalingo.io
tofu output -raw git_url  # git@ssh.osc-fr1.scalingo.com:nitrates-staging.git
```
