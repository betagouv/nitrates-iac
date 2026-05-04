# Setup local Max (premier passage)

Procedure step-by-step pour generer les secrets et les ranger correctement, avant le premier `tofu apply`.

A faire **une seule fois**. Pas de validation ni de commit a ce stade.

## 0. Verifier les outils

```bash
tofu version          # >= 1.11
sops --version        # >= 3.9
age --version         # >= 1.2
scalingo version      # CLI Scalingo
```

Si manquant : `brew install opentofu sops age scalingo`.

## 1. Cle age (chiffrement secrets SOPS)

```bash
mkdir -p ~/.config/sops/age
age-keygen -o ~/.config/sops/age/keys.txt
chmod 600 ~/.config/sops/age/keys.txt
```

Le fichier contient :
- une ligne `# created: ...`
- une ligne `# public key: age1xxxxx...`  ← **a recuperer pour la suite**
- une ligne avec la cle privee `AGE-SECRET-KEY-1...`  ← **ne jamais lire ni copier**

Recuperer la pubkey :

```bash
grep '^# public key:' ~/.config/sops/age/keys.txt
# affiche : # public key: age1qxh5z6...
```

Copier juste la valeur `age1...`.

### Ranger la pubkey

Coller la pubkey dans `.sops.yaml` du repo, en remplacant le placeholder :

```yaml
creation_rules:
  - path_regex: envs/.*/secrets\.enc\.yaml$
    encrypted_regex: "^(.*)$"
    age: age1qxh5z6tonidicirealpubkey...
```

### Ranger la privkey

**Elle reste dans `~/.config/sops/age/keys.txt`. Ne pas la copier ailleurs.**

### Indiquer a SOPS ou trouver la privkey

SOPS ne regarde **pas** automatiquement dans `~/.config/sops/age/keys.txt` selon la version. Pour eviter l'erreur `identity did not match any of the recipients`, exporter dans `~/.config/zsh/secrets.zsh` :

```bash
export SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
```

Puis `source ~/.zshrc`.

Optionnel mais recommande : faire un backup chiffre dans 1Password (item type "Secure Note", coller le contenu du fichier). Sinon : si tu perds ton Mac, tu perds l'acces aux secrets.

## 2. Passphrase chiffrement state Tofu

Generer une passphrase forte :

```bash
openssl rand -base64 32
# exemple : XK9mP3vN7qR2bL5wY8tH4jD6sF1cZ0aE
```

### Ranger la passphrase

Trois endroits possibles, par ordre de preference :

**a) 1Password (recommande)** : item dedie "nitrates-iac TF_VAR_encryption_passphrase staging".

**b) Fichier shell non-versionne** :

```bash
# dans ~/.config/zsh/secrets.zsh (deja utilise pour SCALINGO_API_TOKEN)
export TF_VAR_encryption_passphrase='XK9mP3vN7qR2bL5wY8tH4jD6sF1cZ0aE'
```

Note : le prefixe `TF_VAR_` est important. OpenTofu lit automatiquement `TF_VAR_<name>` et le mappe sur `var.<name>` dans le code. Pas de prefixe = la variable n'est pas vue par Tofu.

Puis `source ~/.config/zsh/secrets.zsh` (ou ouvrir un nouveau shell si charge automatiquement).

**c) Variable d'env exportee a la main a chaque session** : OK pour debug, pas pour usage regulier.

## 3. Secrets Django staging

Trois valeurs a generer.

### DJANGO_SECRET_KEY

```bash
openssl rand -base64 50 | tr -d '\n'
# exemple : K9pX2vM7qR4nL8sT5jH3wY6bF1cZ0aE9dG2iN5oP8rT1uV4...
```

### DJANGO_HASH_SALT_KEY

```bash
openssl rand -base64 50 | tr -d '\n'
# exemple : autre valeur, jamais reutiliser le meme rand que SECRET_KEY
```

### DJANGO_ADMIN_URL

URL random pour l'admin Django (anti-bot). Format : suffixe random + `-admin/`.

```bash
echo "$(openssl rand -hex 4)-admin/"
# exemple : 8f3e7a2c-admin/
```

### Ranger dans secrets.enc.yaml

```bash
cd ~/Data/betagouv/dev/nitrates-iac/envs/staging
cp secrets.enc.yaml.example secrets.enc.yaml
```

Editer `secrets.enc.yaml` (en clair pour l'instant) avec les 3 valeurs generees :

```yaml
django_secret_key: "K9pX2vM7qR4nL8sT5jH3wY6bF1cZ0aE9dG2iN5oP8rT1uV4..."
django_hash_salt_key: "autre-valeur-rand-base64-50"
django_admin_url: "8f3e7a2c-admin/"
```

Chiffrer :

```bash
sops --encrypt --in-place secrets.enc.yaml
```

Verifier que le fichier est chiffre :

```bash
head secrets.enc.yaml
# Doit afficher du YAML avec des champs ENC[AES256_GCM,...] et un block sops: en bas
```

Si tu vois encore les valeurs en clair => le chiffrement n'a pas marche, **ne pas committer**.

### Backup hors-repo (optionnel)

Les valeurs sont dans le state Tofu chiffre + dans `secrets.enc.yaml` chiffre. Si tu perds la cle age ET la passphrase => tu peux toujours les regenerer (rotation), mais Django invalidera les sessions actives. Pour staging c'est OK.

Si tu veux quand meme un backup : 1Password, item "nitrates-staging Django secrets", coller les 3 valeurs.

## 4. Verifier les env vars du shell

Avant de lancer Tofu :

```bash
# Doivent etre tous setees (sans afficher la valeur) :
[ -n "$SCALINGO_API_TOKEN" ] && echo "SCALINGO_API_TOKEN OK" || echo "SCALINGO_API_TOKEN MISSING"
[ -n "$SCALINGO_REGION" ]    && echo "SCALINGO_REGION OK"    || echo "SCALINGO_REGION MISSING"
[ -n "$TF_VAR_encryption_passphrase" ] && echo "TF_VAR_encryption_passphrase OK" || echo "TF_VAR_encryption_passphrase MISSING"
[ -n "$SOPS_AGE_KEY_FILE" ]   && echo "SOPS_AGE_KEY_FILE OK"   || echo "SOPS_AGE_KEY_FILE MISSING"
```

Si une var manque : retour aux etapes 1-3 ou ajouter dans `~/.config/zsh/secrets.zsh`.

## 5. Recap fichiers / variables

| Quoi | Ou | Versionne ? |
|---|---|---|
| Cle age **privee** | `~/.config/sops/age/keys.txt` | NON |
| Cle age **publique** | `nitrates-iac/.sops.yaml` | OUI (en clair) |
| Passphrase state Tofu | `~/.config/zsh/secrets.zsh` (env var) | NON |
| Token API Scalingo | `~/.config/zsh/secrets.zsh` (env var) | NON |
| 3 secrets Django (clair) | nulle part de durable | — |
| 3 secrets Django (chiffres) | `nitrates-iac/envs/staging/secrets.enc.yaml` | OUI (chiffre) |
| State Tofu | `nitrates-iac/envs/staging/terraform.tfstate` | OUI (chiffre) |

## 6. Quand tu as fini, dis-moi

A partir de la, on lance ensemble :

1. `tofu init`
2. `tofu import` × 4 (app, addon postgres, container web, container worker)
3. `tofu plan` — on review le diff ensemble avant apply
4. `tofu apply` — uniquement apres ton GO sur le plan

## En cas de pepin

- **`age-keygen` echoue** : verifier permissions sur `~/.config/sops`.
- **`sops --encrypt` echoue** : `.sops.yaml` mal forme ou pubkey age incorrecte. Verifier que la regex `path_regex` matche bien le chemin du fichier.
- **`sops` ne deconne pas le fichier mais Tofu non plus apres** : `sops --decrypt secrets.enc.yaml` doit afficher les valeurs en clair => si oui, c'est OK cote sops.
- **Tu as expose la cle privee age par erreur (paste publique, log, etc.)** : revoquer = generer une nouvelle cle + `sops updatekeys` + commit. Les valeurs en clair sont compromises => rotation des 3 secrets Django + `tofu apply` pour pousser les nouveaux.
