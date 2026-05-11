# Gestion des secrets

Deux usages distincts, deux mecanismes :

| Usage | Mecanisme | Cle | Stockage |
|---|---|---|---|
| Secrets d'input (env vars Django sensibles) | **SOPS + age** | Cle age locale `~/.config/sops/age/keys.txt` | Fichier `secrets.enc.yaml` chiffre, commite dans git |
| Chiffrement du `terraform.tfstate` | **OpenTofu native state encryption (PBKDF2)** | Passphrase via env var `TF_VAR_encryption_passphrase` | `terraform.tfstate` chiffre commite dans git |

Pourquoi 2 mecanismes : age/SOPS gere un format YAML editable (les secrets evoluent), PBKDF2 gere du binaire (le state). Tenter de tout faire avec une seule cle complique le tooling sans benefice. La cle age **et** la passphrase doivent etre transmises hors-repo aux nouveaux devs (canal securise type 1Password).

## Regle absolue : aucun secret en clair dans une conversation

Aucun secret (password, token, URL admin, cle privee) ne doit transiter en clair dans une conversation Claude Code, un Slack/email/ticket public, un commit de debug, etc. Memes pour debug temporaire.

Quand on doit manipuler un secret :

1. **Generation** : commande lancee dans terminal natif local. La valeur n'apparait que dans le terminal.
2. **Stockage** : copy/paste direct vers SOPS / 1Password / env var. Pas d'intermediaire chat.
3. **Verification** : checks redactes uniquement.
   ```bash
   [ -n "$VAR" ] && echo OK || echo MISSING
   scalingo --app X env | grep '^VAR=' | sed 's/=.*/=<set>/'
   ```
4. **Bash dumps** : avant `set` / `env` / `os.environ` complet sur un dyno, prevoir un filtre :
   ```bash
   env | grep -v -E '(PASSWORD|SECRET|KEY|TOKEN|URL|DSN)'
   ```

Si un secret a ete expose par erreur : rotation immediate (cf. [`runbook.md`](runbook.md) section rotation).

## SOPS + age (secrets d'input)

### Premier setup

```bash
mkdir -p ~/.config/sops/age
age-keygen -o ~/.config/sops/age/keys.txt
chmod 600 ~/.config/sops/age/keys.txt

# Recuperer la pubkey
grep '^# public key:' ~/.config/sops/age/keys.txt
# Exemple : age1qxh5z6...
```

La pubkey est commitee dans `.sops.yaml`. La privkey ne quitte JAMAIS la machine.

### Indiquer a SOPS ou trouver la privkey

SOPS ne regarde **pas** automatiquement dans `~/.config/sops/age/keys.txt` selon la version. Exporter dans `~/.config/zsh/secrets.zsh` :

```bash
export SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
```

### Editer un secret

```bash
sops envs/staging/secrets.enc.yaml
```

Le fichier s'ouvre dechiffre dans `$EDITOR`, sauvegarde => re-chiffre automatiquement.

### Onboarder un nouveau dev

1. Le nouveau dev genere sa cle age (`age-keygen`) et te transmet sa pubkey
2. Tu l'ajoutes dans `.sops.yaml` (champ `age`, separe par virgule des autres pubkeys)
3. Tu re-chiffres le fichier pour que les deux cles puissent le lire :
   ```bash
   sops updatekeys envs/staging/secrets.enc.yaml
   ```
4. Commit + push

### Off-boarder un dev

1. Retirer sa pubkey de `.sops.yaml`
2. `sops updatekeys envs/staging/secrets.enc.yaml`
3. **Rotation des secrets** : le dev partant a vu les valeurs en clair lors de son onboarding/usage. Generer de nouvelles valeurs :
   ```bash
   sops envs/staging/secrets.enc.yaml   # remplace les 3 valeurs
   tofu apply                           # pousse sur Scalingo
   ```

## OpenTofu state encryption (PBKDF2)

### Premier setup

Choisir une passphrase forte (≥ 24 caracteres), la stocker hors-repo (1Password recommande).

```bash
openssl rand -base64 32
# exemple : XK9mP3vN7qR2bL5wY8tH4jD6sF1cZ0aE
```

A mettre dans `~/.config/zsh/secrets.zsh` :

```bash
export TF_VAR_encryption_passphrase='<la_passphrase>'
```

**Note** : le prefixe `TF_VAR_` est important. OpenTofu lit automatiquement les env vars `TF_VAR_<name>` et les mappe sur `var.<name>` declarees dans le code Tofu (cf. `envs/staging/encryption.tf`).

### Verifier que le state est chiffre

Apres un `tofu apply`, le fichier `envs/staging/terraform.tfstate` doit etre du JSON contenant un champ `encrypted_data` (et **pas** des resources lisibles en clair) :

```bash
head -c 200 envs/staging/terraform.tfstate
# Doit afficher du JSON avec "encrypted_data": "..." et pas de noms de resources Scalingo
```

### Rotation de la passphrase

Voir la [doc OpenTofu key rotation](https://opentofu.org/docs/language/state/encryption/#key-rotation). Resume :

1. Editer temporairement `envs/staging/encryption.tf` pour passer en mode `fallback` qui supporte ancienne + nouvelle passphrase
2. Exporter `TF_VAR_encryption_passphrase_old=...` (l'ancienne) et `TF_VAR_encryption_passphrase=...` (la nouvelle)
3. `tofu apply -refresh-only` re-chiffre le state avec la nouvelle
4. Retirer le fallback de `encryption.tf`, retirer `TF_VAR_encryption_passphrase_old` du shell
5. Commit le state re-chiffre

## Inventaire des secrets staging

Cles dans `envs/staging/secrets.enc.yaml` (chiffrees SOPS, exposees comme env vars Scalingo via `secrets.tf`) :

| Cle YAML | Env var Scalingo | Source / rotation |
|---|---|---|
| `django_secret_key` | `DJANGO_SECRET_KEY` | `openssl rand -base64 50 \| tr -d '\n'` |
| `django_hash_salt_key` | `DJANGO_HASH_SALT_KEY` | `openssl rand -base64 50 \| tr -d '\n'` |
| `django_admin_url` | `DJANGO_ADMIN_URL` | `echo "$(openssl rand -hex 4)-admin/"` |
| `proconnect_client_id` | `PROCONNECT_CLIENT_ID` | Console partenaires ProConnect |
| `proconnect_client_secret` | `PROCONNECT_CLIENT_SECRET` | Console partenaires ProConnect (rotation = recreer cote ProConnect) |
| `proconnect_domain` | `PROCONNECT_DOMAIN` | Doc ProConnect ([valeur_ac_domain](https://partenaires.proconnect.gouv.fr/docs/ressources/valeur_ac_domain)). Integration : `fca.integ01.dev-agentconnect.fr`. Prod : `auth.agentconnect.gouv.fr`. |

Le domaine ProConnect n'est pas un secret au sens strict mais on le range avec les autres pour eviter un hardcode dans `main.tf` et faciliter la bascule integration -> prod.

## Modele de menace

Ce qui est **chiffre dans le repo git** (donc safe a pousser sur betagouv public) :
- `envs/staging/secrets.enc.yaml` (chiffre par cle age)
- `envs/staging/terraform.tfstate` (chiffre par PBKDF2 passphrase)

Ce qui **n'est PAS dans le repo** :
- Cle age privee (`~/.config/sops/age/keys.txt`)
- Passphrase Tofu state (env var `TF_VAR_encryption_passphrase`)
- Token API Scalingo (`SCALINGO_API_TOKEN`)
- Password admin Django (1Password)

Pour qu'un attaquant deverrouille les secrets staging, il faut compromettre **a la fois** :
- Acces au repo git (publique sur betagouv ou cloné chez nous)
- Cle age privee **OU** passphrase state Tofu (pour les secrets correspondants)

## Ce qu'il NE faut JAMAIS faire

- Commiter `~/.config/sops/age/keys.txt` (privkey age)
- Commiter `.tfvars` non chiffre contenant des secrets
- Mettre `TF_VAR_encryption_passphrase` dans un fichier commite
- `tofu output` sur une variable sensitive sans `-raw` ni redirection (la valeur s'affiche dans le terminal)
- `sops decrypt > secrets.dec.yaml` puis oublier le fichier (gitignore protege contre le commit, mais le fichier traine sur disque)
- Coller un secret dans une conversation chat / Slack / ticket (cf. regle absolue plus haut)
