# Runbook ops

Procedures operationnelles pour le deploiement nitrates.

## Prerequis

- Outils installes : `tofu`, `sops`, `age`, `scalingo` (cf. [README](../README.md)).
- Cle age locale generee, pubkey commitee dans `.sops.yaml`.
- `SCALINGO_API_TOKEN`, `SCALINGO_REGION=osc-fr1`, `TF_ENCRYPTION_PASSPHRASE` exportes.
- Worktree de deploy code applicatif : `~/Data/betagouv/deploy/envergo-nitrates` (branche `deploy/staging`).

## Premier deploy (staging, app deja creee a la main)

```bash
cd ~/Data/betagouv/dev/nitrates-iac/envs/staging

# Verifier que l'auth est bonne et que l'app est visible
scalingo apps | grep nitrates-staging

# Recuperer l'addon ID Postgres existant
scalingo --app nitrates-staging addons
# Note l'ID de l'addon postgresql (ad-XXXX-...)

# Init Tofu
tofu init

# Creer les secrets
cp secrets.enc.yaml.example secrets.enc.yaml
# Generer les valeurs :
#   openssl rand -base64 50  # pour DJANGO_SECRET_KEY
#   openssl rand -base64 50  # pour DJANGO_HASH_SALT_KEY
#   echo "$(openssl rand -hex 4)-admin/"  # pour DJANGO_ADMIN_URL
# Remplir secrets.enc.yaml puis :
sops --encrypt --in-place secrets.enc.yaml

# Importer les ressources existantes (ATTENTION : remplacer l'addon ID par celui releve)
tofu import module.nitrates_staging.scalingo_app.this nitrates-staging
tofu import module.nitrates_staging.scalingo_addon.postgresql <addon-id>
tofu import 'module.nitrates_staging.scalingo_container_type.web' nitrates-staging:web
tofu import 'module.nitrates_staging.scalingo_container_type.worker' nitrates-staging:worker

# Verifier le diff (en particulier le downsize Postgres 4096 -> 512)
tofu plan

# Apply
tofu apply

# Recuperer l'URL git
tofu output -raw git_url
```

Apres `tofu apply`, les env vars sont setees et le scaling est en place. **L'app n'a pas encore de code deploye.**

## Deployer le code applicatif

```bash
cd ~/Data/betagouv/deploy/envergo-nitrates

# Une seule fois : ajouter le remote
git remote add scalingo "$(cd ~/Data/betagouv/dev/nitrates-iac/envs/staging && tofu output -raw git_url)"

# Push (Scalingo build a partir d'ici)
git push scalingo deploy/staging:master

# Surveiller le build
scalingo --app nitrates-staging logs --follow
```

Le `Procfile` du repo applicatif contient :
- `postcompile: bash bin/build_assets.sh` — compile les assets (npm, collectstatic, compilemessages).
- `web: bash bin/start_web.sh` — gunicorn.
- `postdeploy: bash bin/post_deploy.sh` — `python manage.py migrate`.

Donc apres push, Scalingo build, lance `migrate`, puis demarre `web`.

## Daily : update env vars

```bash
cd ~/Data/betagouv/dev/nitrates-iac/envs/staging
# Editer le fichier secrets ou les env vars dans main.tf
sops secrets.enc.yaml             # secrets
# OU edit envs/staging/main.tf    # env vars non sensibles
tofu plan
tofu apply
```

Pas besoin de `git push scalingo` apres : seules les env vars sont mises a jour, l'app redemarre automatiquement.

## Daily : voir les logs

```bash
scalingo --app nitrates-staging logs --follow
scalingo --app nitrates-staging logs -n 200
```

## Daily : ouvrir un shell dans l'app

```bash
scalingo --app nitrates-staging run bash
# ou directement :
scalingo --app nitrates-staging run python manage.py shell
```

## Daily : import dataset SIG

(Place-holder, sera renseigne quand les imports seront stabilises.)

```bash
# Depuis un dyno one-off
scalingo --app nitrates-staging run bash
# A l'interieur :
curl -L -o /tmp/zv.zip <URL_PUBLIQUE_SANDRE>
unzip /tmp/zv.zip -d /tmp/zv
python manage.py import_nitrates_zv --file /tmp/zv/<fichier.shp>
```

## Rollback du code

```bash
# Lister les deployments
scalingo --app nitrates-staging deployments

# Re-deployer un commit precedent
git push scalingo <sha>:master --force
```

## Rollback de l'infra

Tofu state encrypte commite => `git checkout <sha-precedent> envs/staging/terraform.tfstate && tofu apply`.
**Attention** : un rollback du state cree des resources zombies si la realite Scalingo a evolue. Toujours `tofu plan` avant.

## Recreer l'app from scratch (cas extreme)

```bash
# Etape 1 : detruire ce que Tofu connait
cd ~/Data/betagouv/dev/nitrates-iac/envs/staging
tofu destroy

# Etape 2 : recreer
tofu apply

# Etape 3 : redeployer le code
cd ~/Data/betagouv/deploy/envergo-nitrates
git push scalingo deploy/staging:master --force
```

## Debug : env var manquante au boot

Symptomes : l'app crash au demarrage, `scalingo logs` montre `KeyError` ou `ImproperlyConfigured`.

```bash
# Lister les env vars actuellement setees
scalingo --app nitrates-staging env

# Comparer avec ce que Tofu pense avoir mis
tofu state show 'module.nitrates_staging.scalingo_app.this' | grep -A 100 environment
```

Si une var manque dans l'app mais existe dans le state Tofu : `tofu apply -refresh-only` puis `tofu apply`.

## Limites

- Pas de CI : les apply se font manuellement en local. Risque de drift entre apply et reality si plusieurs personnes manipulent en meme temps.
- Pas de locking : si deux personnes lancent `tofu apply` en meme temps, le state se corrompt. Coordination manuelle.
- Pas de prod : la procedure prod sera definie quand on creera `envs/prod/`.
