# nitrates-iac

Infrastructure-as-Code pour le simulateur **nitrates** (Min. Agriculture / beta.gouv.fr), hebergement Scalingo region `osc-fr1`, projet `incubateur-agriculture/nitrates`.

Ce repo gere la couche infra (apps Scalingo, Postgres, env vars, scaling, domaines). Le code applicatif vit dans le repo Django `envergo-nitrates`.

## Stack

- **OpenTofu** (commande `tofu`, fork open source de Terraform).
- **Provider Scalingo** officiel (`Scalingo/scalingo`).
- **SOPS** + **age** pour les secrets d'input commites chiffres.
- **State encryption** native OpenTofu (PBKDF2 + passphrase).

Voir [`docs/secrets.md`](docs/secrets.md) pour les details secrets.

## Layout

```
nitrates-iac/
  modules/scalingo-app/   # module reutilisable: app + postgres + env + scaling + domains
  envs/staging/           # instanciation pour nitrates-staging
  envs/prod/              # (a venir)
  docs/                   # runbook, secrets
  scripts/                # bootstrap, apply wrapper (a venir)
```

## Setup machine

```bash
# 1. Outils (macOS)
brew install opentofu sops age scalingo

# 2. Cle age (UNE seule fois, en local, jamais commitee)
mkdir -p ~/.config/sops/age
age-keygen -o ~/.config/sops/age/keys.txt
chmod 600 ~/.config/sops/age/keys.txt

# 3. Recuperer la pubkey age
grep '^# public key:' ~/.config/sops/age/keys.txt

# 4. Renseigner la pubkey dans .sops.yaml du repo (placeholder a remplacer au bootstrap)

# 5. Auth Scalingo (si pas deja fait)
scalingo login
# Token API expose en env var (ex dans ~/.config/zsh/secrets.zsh) :
# export SCALINGO_API_TOKEN="..."
# export SCALINGO_REGION="osc-fr1"

# 6. Passphrase de chiffrement du state Tofu
# A choisir UNE fois, partagee hors du repo (1Password, etc.)
# export TF_ENCRYPTION_PASSPHRASE="..."
```

## Workflow quotidien

Voir [`envs/staging/README.md`](envs/staging/README.md).

## Etat actuel (2026-04-30)

- App `nitrates-staging` provisionnee a la main avant Tofu (postgresql-starter-4096, jamais deployee).
- Premier `tofu apply` non encore execute : il fera l'**import** des ressources existantes puis appliquera les ajustements (downsize Postgres en `starter-512`, env vars, scaling).
- Pas de prod encore.
- Pas de CI : tofu apply lance manuellement en local.

## Limitations connues / dette technique

- **State local commite** : pas de backend distant, pas de locking concurrent. Tolere en solo, **bloquant pour CI**. A migrer avant bascule GitHub Actions.
- **Bootstrap manuel partiel** : creation initiale de l'app et de l'addon faite via dashboard Scalingo. Tofu fait l'import a posteriori.
- **Secrets staging** : 3 valeurs (DJANGO_SECRET_KEY, DJANGO_HASH_SALT_KEY, DJANGO_ADMIN_URL). Tout le reste (S3, Sentry, Sendinblue) est valeur bidon car non utilise par nitrates au boot.

## Onboarding nouveau dev

1. Cloner ce repo.
2. Installer outils (cf. plus haut).
3. Generer sa cle age locale.
4. Demander a un dev existant d'ajouter sa pubkey age dans `.sops.yaml` et de re-chiffrer les secrets : `sops updatekeys envs/staging/secrets.enc.yaml`.
5. Recuperer la passphrase du state via canal securise hors-repo.
6. Demander a etre ajoute comme collaborator sur l'app Scalingo (manuel cote dashboard pour l'instant).
