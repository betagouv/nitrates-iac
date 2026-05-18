# nitrates-iac

Infrastructure-as-Code pour le simulateur **nitrates** (Min. Agriculture / beta.gouv.fr).

Hebergement : Scalingo, region `osc-fr1`, projet `incubateur-agriculture/nitrates`.

Ce repo gere la couche infra (apps Scalingo, Postgres, env vars, scaling, domaines) via OpenTofu. Le code applicatif vit dans le repo Django `envergo-nitrates` et se deploie via `git push scalingo`.

## Stack

- **OpenTofu** (commande `tofu`, fork open source de Terraform)
- Provider [Scalingo officiel](https://github.com/Scalingo/terraform-provider-scalingo)
- **SOPS + age** pour les secrets d'input commites chiffres
- **State encryption** native OpenTofu (PBKDF2 + passphrase)

Voir [`docs/secrets.md`](docs/secrets.md) pour les details du modele de secrets.

## Layout

```
nitrates-iac/
├── modules/scalingo-app/        # module reutilisable: app + postgres + env + scaling + domains
├── envs/
│   ├── staging/                 # instanciation pour nitrates-staging
│   └── prod/                    # (a venir)
├── docs/
│   ├── setup-local.md           # premier setup d'une machine
│   ├── secrets.md               # modele SOPS + state encryption
│   └── runbook.md               # procedures ops courantes
└── README.md                    # ce fichier
```

## Etat actuel (2026-05-08)

- App `nitrates-staging` deployee, fonctionnelle, accessible derriere lockdown auth admin
- Postgres `starter-4096` (workaround OOM ST_SimplifyPreserveTopology — re-downsizable a `512` quand simplification materialisee cote DB)
- Imports SIG :
  - **ZV nitrates (Sandre)** : SKIP auto par defaut (Sandre instable), import manuel via `--file` (cf. runbook)
  - **Departments (IGN ADMIN EXPRESS)** : auto au deploy via `--url` data.geopf.fr (.7z, 250 Mo)
- Pas de prod encore : `envs/prod/` sera scaffoldée le moment venu

## Quickstart

**Premier setup d'une machine** : voir [`docs/setup-local.md`](docs/setup-local.md).

**Operations courantes** (deploy, rotation secrets, rollback, debug) : voir [`docs/runbook.md`](docs/runbook.md).

**Workflow staging au quotidien** : voir [`envs/staging/README.md`](envs/staging/README.md).

## Limitations connues

- **State Tofu local commite chiffre** : pas de backend distant, pas de locking concurrent. Tolere en solo, **bloquant pour CI**. A migrer avant bascule GitHub Actions.
- **User Postgres par defaut Scalingo non rotable** : `<app>_st_<n>` est protege patroni Scalingo, son password ne peut etre change. En cas de leak, recreer l'addon (= perte de donnees) ou assumer le compromis. Pratique a appliquer dans `envs/prod/` : creer un user app dedie des le setup initial.
- **`/geojson/zv/` cold cache lent (~28s)** : la view fait `ST_SimplifyPreserveTopology` runtime sur 8 polygones de 100k km². Cache 24h Django masque le probleme entre cold starts. A materialiser cote DB pour fix definitif.

## Onboarding nouveau dev

1. Cloner ce repo
2. Suivre [`docs/setup-local.md`](docs/setup-local.md) pour installer les outils, generer la cle age, etc.
3. Demander a un dev existant d'ajouter ta pubkey age dans `.sops.yaml` et de re-chiffrer les secrets : `sops updatekeys envs/staging/secrets.enc.yaml`
4. Recuperer la passphrase du state Tofu via canal securise hors-repo (1Password)
5. Demander a etre ajoute comme collaborator sur l'app Scalingo (manuel cote dashboard)
