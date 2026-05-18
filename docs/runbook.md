# Runbook ops

Procedures operationnelles pour `nitrates-staging`. Pour la prod (a venir), copier-adapter.

## Prerequis

- Outils : `tofu`, `sops`, `age`, `scalingo` (cf. [setup-local.md](setup-local.md))
- Cle age locale + pubkey commitee dans `.sops.yaml`
- Env vars exportees dans `~/.config/zsh/secrets.zsh` :
  - `SCALINGO_API_TOKEN`
  - `SCALINGO_REGION=osc-fr1`
  - `TF_VAR_encryption_passphrase`
  - `SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt`
- Worktree de deploy code applicatif : `~/Data/betagouv/deploy/envergo-nitrates` (branche `deploy/staging`)

Verifier en une commande :

```bash
[ -n "$SCALINGO_API_TOKEN" ]            && echo "SCALINGO_API_TOKEN OK"            || echo "SCALINGO_API_TOKEN MISSING"
[ -n "$SCALINGO_REGION" ]               && echo "SCALINGO_REGION OK"               || echo "SCALINGO_REGION MISSING"
[ -n "$TF_VAR_encryption_passphrase" ]  && echo "TF_VAR_encryption_passphrase OK"  || echo "TF_VAR_encryption_passphrase MISSING"
[ -n "$SOPS_AGE_KEY_FILE" ]             && echo "SOPS_AGE_KEY_FILE OK"             || echo "SOPS_AGE_KEY_FILE MISSING"
```

---

## Daily : update env vars / secrets

```bash
cd ~/Data/betagouv/dev/nitrates-iac/envs/staging

# Pour les env vars non sensibles : edit envs/staging/main.tf
# Pour les secrets : sops envs/staging/secrets.enc.yaml

tofu plan
tofu apply
```

L'app redemarre automatiquement apres `apply` (Tofu trigger un restart Scalingo). Pas besoin de `git push scalingo` apres une simple modif env var.

## Daily : voir les logs

```bash
scalingo --app nitrates-staging logs --follow
scalingo --app nitrates-staging logs -n 200

# Filtrer les vraies erreurs en suivant en temps reel :
scalingo --app nitrates-staging logs --follow | grep -E "Traceback|ERROR|status=5"
```

## Daily : ouvrir un shell dans l'app

```bash
scalingo --app nitrates-staging run bash
# ou directement :
scalingo --app nitrates-staging run python manage.py shell
```

## Daily : deployer un nouveau commit applicatif

Pre-requis : remote `scalingo` ajoute (cf. "Premier deploy" plus bas).

```bash
cd ~/Data/betagouv/deploy/envergo-nitrates

# Recuperer le code a deployer (depuis le repo applicatif, alignement
# strict sur ce qui est sur origin-betagouv/main par exemple)
git fetch origin-betagouv
git reset --hard origin-betagouv/main   # ou merge --ff-only, selon contexte

# Push : declenche build + post_deploy.sh
git push scalingo deploy/staging:master
```

Le `Procfile` du repo applicatif fait :
1. `postcompile: bash bin/build_assets.sh` — npm build, collectstatic, compilemessages
2. `web: bash bin/start_web.sh` — gunicorn
3. `postdeploy: bash bin/post_deploy.sh` — `manage.py migrate` puis imports SIG (cf. ci-dessous)

---

## Imports SIG

### Departments (auto au deploy)

Source : IGN ADMIN EXPRESS COG, telechargee a chaque deploy depuis `data.geopf.fr` (URL stable, fichier .7z 250 Mo, decompresse via `py7zr`).

Skipper si IGN down :

```bash
scalingo --app nitrates-staging env-set SKIP_NITRATES_DEPARTMENTS_IMPORT=1
scalingo --app nitrates-staging restart
```

Re-activer apres :

```bash
scalingo --app nitrates-staging env-unset SKIP_NITRATES_DEPARTMENTS_IMPORT
scalingo --app nitrates-staging restart
```

### ZV nitrates (manuel staging)

Sandre est instable, donc l'auto-import est **off** par defaut sur staging (`SKIP_NITRATES_ZV_IMPORT=1`).

Procedure manuelle quand on a un fichier local (.shp ou .zip) :

**1. Preparer un script local** `/tmp/import_zv_remote.sh` (executable, voir backup local de Max ou recreer) :

```bash
#!/bin/bash
set -e
WORK="${HOME}/zv_import"
mkdir -p "${WORK}"
unzip -o /tmp/uploads/ZoneVuln_delimitation_EU-shp-2026-05-06.zip -d "${WORK}"
SHP=$(find "${WORK}" -name "*.shp" | head -1)
echo "Found shapefile: $SHP"
cd "${HOME}"
python manage.py import_nitrates_zv --file "$SHP"
```

(Adapter le nom du .zip a ce que tu as en local.)

**2. Lancer dans un terminal natif (TTY requis)** :

```bash
scalingo --app nitrates-staging run \
  --file /Users/max/Data/betagouv/raw_bdd/mvp/ZoneVuln_delimitation_EU-shp-2026-05-06.zip \
  --file /tmp/import_zv_remote.sh \
  -- bash /tmp/uploads/import_zv_remote.sh
```

L'import est idempotent (cle naturelle Sandre : `inspireid`, fallback `CdEuZoneVu`). Rejouer N fois = meme resultat qu'1 fois.

Quand Sandre redevient stable, basculer en auto :

```bash
scalingo --app nitrates-staging env-unset SKIP_NITRATES_ZV_IMPORT
scalingo --app nitrates-staging restart
```

---

## Rotation des secrets

### DJANGO_SECRET_KEY / DJANGO_HASH_SALT_KEY / DJANGO_ADMIN_URL

Generer les valeurs **dans un autre terminal** (ne PAS les coller dans un transcript de chat) :

```bash
openssl rand -base64 50 | tr -d '\n'         # SECRET_KEY
openssl rand -base64 50 | tr -d '\n'         # HASH_SALT_KEY
echo "$(openssl rand -hex 4)-admin/"          # ADMIN_URL
```

Editer `secrets.enc.yaml` :

```bash
cd ~/Data/betagouv/dev/nitrates-iac/envs/staging
sops secrets.enc.yaml
# Coller les nouvelles valeurs dans l'editeur, sauvegarder, fermer.
```

Pousser :

```bash
tofu apply
```

L'app redemarre, toutes les sessions actives sont invalidees.

Verifier post-rotation :

```bash
scalingo --app nitrates-staging env | grep -E '^DJANGO_(SECRET|HASH|ADMIN_URL)' | sed 's/=.*/=<set>/'
# doit afficher 3 lignes <set>
```

### Password admin Django

```bash
scalingo --app nitrates-staging run python manage.py changepassword <username>
```

Interactif. Stocker le nouveau password dans 1Password.

### ProConnect : provisionner / revoquer un admin

Le simulateur nitrates utilise ProConnect comme SSO admin. Aucune creation
de compte spontanee : seuls les emails pre-provisionnes peuvent se connecter.

```bash
# Provisionner (acces admin classique)
scalingo --app nitrates-staging run \
  python manage.py provision_admin --email max@example.com --name "Max"

# Provisionner (superuser : acces a tout)
scalingo --app nitrates-staging run \
  python manage.py provision_admin --email foo@bar.fr --superuser

# Revoquer (le compte reste, mais perd is_staff/is_superuser)
scalingo --app nitrates-staging run \
  python manage.py provision_admin --email foo@bar.fr --revoke
```

Idempotent : on peut rejouer N fois sans risque. La 1ere connexion
ProConnect remplit `proconnect_sub` qui sert ensuite de cle de
reconciliation primaire (l'email reste fallback).

### ProConnect : rotation client_secret

```bash
# 1. Generer un nouveau secret cote console partenaires ProConnect
#    (https://partenaires.proconnect.gouv.fr/), copier la valeur.

# 2. Editer SOPS
cd ~/Data/betagouv/dev/nitrates-iac/envs/staging
sops secrets.enc.yaml
# Remplacer proconnect_client_secret, sauvegarder.

# 3. Pousser
tofu apply
# L'app redemarre, tous les flows OIDC en cours sont casse mais les
# sessions Django actives restent valides (cookie sessionid).
```

### Password Postgres (limitation Scalingo)

Le user Postgres par defaut (`<app>_st_<n>`, ex `nitrates_st_9834`) est **protege patroni**. Pas rotable par `ALTER USER`, ni supprimable.

**Si la `DATABASE_URL` est compromise** :
- **Compromis acceptable** : assumer (DB non exposee publiquement, accessible uniquement via Scalingo CLI authentifie).
- **Compromis inacceptable** : seul moyen propre = recreer l'addon Postgres (perte de donnees, downtime).

**Pour la prod : creer un user app dedie des le setup initial** :

```sql
-- Une fois, juste apres provisionning de l'addon :
CREATE USER nitrates_app WITH PASSWORD '<rand>';
GRANT ALL PRIVILEGES ON DATABASE <db_name> TO nitrates_app;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO nitrates_app;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO nitrates_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO nitrates_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO nitrates_app;
```

Puis override `DATABASE_URL` cote Scalingo pour pointer sur `nitrates_app` au lieu du user systeme. Le user `nitrates_app` est rotable a volonte.

---

## Rollback du code applicatif

```bash
# Lister les deployments
scalingo --app nitrates-staging deployments

# Re-deployer un commit precedent depuis le worktree applicatif
cd ~/Data/betagouv/deploy/envergo-nitrates
git push scalingo <sha>:master --force
```

## Rollback de l'infra Tofu

```bash
cd ~/Data/betagouv/dev/nitrates-iac/envs/staging

# Voir les versions precedentes du state (chiffre, illisible direct, mais
# l'historique git existe)
git log --oneline envs/staging/terraform.tfstate

# Restaurer le state d'un commit precedent (DANGEREUX, lis ce qui suit)
git checkout <sha-precedent> -- envs/staging/terraform.tfstate

# Verifier le diff que Tofu va appliquer (CRUCIAL)
tofu plan

# Si OK, appliquer
tofu apply
```

**Attention** : un rollback du state cree des **resources zombies** si la realite Scalingo a evolue entre temps. **Toujours `tofu plan` avant**, bien lire le diff. Si le diff propose des `destroy` inattendus, abandonner.

## Recreer l'app from scratch (cas extreme)

Pour staging vide, sans donnees critiques, on peut tout casser et recommencer :

```bash
cd ~/Data/betagouv/dev/nitrates-iac/envs/staging

# 1. Detruire ce que Tofu connait (app + addon Postgres)
tofu destroy

# 2. Recreer
tofu apply

# 3. Redeployer le code
cd ~/Data/betagouv/deploy/envergo-nitrates
git push scalingo deploy/staging:master --force
```

Apres le push, le `post_deploy.sh` re-fait le `migrate` + import auto departments depuis IGN. ZV nitrates : import manuel a refaire (cf. plus haut).

**Ne pas faire ca en prod** sans plan de backup/restore explicite.

---

## Premier deploy (machine vierge, app deja provisionnee a la main)

C'est ce qu'on a fait pour staging. Pour reference, ou pour reproduire en prod :

```bash
cd ~/Data/betagouv/dev/nitrates-iac/envs/staging

# Verifier que l'app est visible cote Scalingo
scalingo apps | grep nitrates-staging

# Recuperer l'addon Postgres ID
scalingo --app nitrates-staging addons
# Note l'ID (ad-XXXX-...)

# Init Tofu (telecharge providers, valide la config)
tofu init

# Creer secrets.enc.yaml (cf. section "Rotation" plus haut, mais pour la 1ere fois)
cp secrets.enc.yaml.example secrets.enc.yaml
# Generer 3 valeurs, coller dedans, puis :
sops --encrypt --in-place secrets.enc.yaml

# Importer les ressources existantes dans le state Tofu
tofu import 'module.nitrates_staging.scalingo_app.this' nitrates-staging
tofu import 'module.nitrates_staging.scalingo_addon.postgresql' '<addon-id-releve>'

# Note : containers (web, worker) seront imported APRES le 1er deploy
# (ils n'existent pas tant qu'aucun code n'a tourne).

# Verifier le diff
tofu plan

# Apply (1er apply)
tofu apply

# Recuperer l'URL git Scalingo
tofu output -raw git_url
```

## Premier push code

```bash
cd ~/Data/betagouv/deploy/envergo-nitrates  # worktree dedie deploy

# Une seule fois : ajouter le remote
git remote add scalingo "$(cd ~/Data/betagouv/dev/nitrates-iac/envs/staging && tofu output -raw git_url)"

# Push initial
git push scalingo deploy/staging:master

# Surveiller
scalingo --app nitrates-staging logs --follow
```

---

## Debug : env var manquante au boot

Symptomes : l'app crash au demarrage, `scalingo logs` montre `KeyError` ou `ImproperlyConfigured`.

```bash
# Lister les env vars actuellement setees (sans afficher les valeurs sensibles)
scalingo --app nitrates-staging env | sed -E 's/=(.*PASSWORD|.*KEY|.*TOKEN|.*URL|.*SECRET).*/=<redacted>/'

# Comparer avec ce que Tofu pense avoir mis
tofu state show 'module.nitrates_staging.scalingo_app.this' | grep -A 100 environment
```

Si une var manque dans l'app mais existe dans le state Tofu : `tofu apply -refresh-only` puis `tofu apply`.

## Debug : DB en recovery mode

Symptome : `OperationalError: FATAL: the database system is in recovery mode` dans les logs Django, 500 sur les vues qui touchent la DB.

Causes possibles :
- Crash physique transitoire de l'instance Postgres Scalingo (recovery automatique 5-30s)
- OOM kill si la query est trop lourde pour le plan d'addon (`/geojson/zv/` avec `starter-512` → OOM systematique)

Action :
1. Attendre 1-2 min, retenter
2. Si persistant : `scalingo --app nitrates-staging restart` pour reset le pool de connexions Django
3. Si toujours persistant : verifier les logs Postgres dans le dashboard Scalingo, eventuellement upgrader le plan

## Limites connues

- Pas de CI : tofu apply manuel en local. Risque de drift si plusieurs personnes manipulent en meme temps.
- Pas de locking : si deux personnes lancent `tofu apply` en meme temps, le state se corrompt.
- Pas de prod : la procedure prod sera dans `envs/prod/` quand on creera le scaffolding.
