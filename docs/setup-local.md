# Setup local d'une machine

Procedure step-by-step pour configurer une machine de dev qui peut faire tourner les commandes `tofu` / `sops` / `scalingo` sur ce repo.

A faire **une seule fois** par machine.

## 0. Verifier les outils

```bash
tofu version          # >= 1.11
sops --version        # >= 3.9
age --version         # >= 1.2
scalingo version      # CLI Scalingo
```

Si manquant (macOS) :

```bash
brew install opentofu sops age scalingo
```

## 1. Cle age (chiffrement des secrets SOPS)

```bash
mkdir -p ~/.config/sops/age
age-keygen -o ~/.config/sops/age/keys.txt
chmod 600 ~/.config/sops/age/keys.txt
```

Le fichier contient :
- une ligne `# created: ...`
- une ligne `# public key: age1xxxxx...` ← **a recuperer pour la suite**
- une ligne avec la cle privee `AGE-SECRET-KEY-1...` ← **ne jamais lire ni copier**

Recuperer la pubkey :

```bash
grep '^# public key:' ~/.config/sops/age/keys.txt
```

### Indiquer a SOPS ou trouver la privkey

SOPS ne regarde **pas** automatiquement dans `~/.config/sops/age/keys.txt` selon la version. Exporter dans `~/.config/zsh/secrets.zsh` (ou equivalent shell non versionne) :

```bash
export SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
```

Puis `source ~/.zshrc` (ou ouvrir un nouveau shell).

### Etre ajoute aux destinataires SOPS du repo

Donner ta pubkey age (ligne `age1xxxxx`) a un dev existant deja autorise. Il :
1. L'ajoute dans `.sops.yaml` (champ `age`, separe par virgule des autres pubkeys)
2. Re-chiffre les fichiers existants pour qu'ils soient lisibles par ta cle :
   ```bash
   sops updatekeys envs/staging/secrets.enc.yaml
   ```
3. Commit + push

A partir de la, tu peux ouvrir/editer `secrets.enc.yaml` avec ta cle locale.

### Backup hors-repo (recommande)

Si tu perds ton Mac, tu perds l'acces aux secrets (sauf si un autre dev t'aide a re-onboarder). Backup recommande dans 1Password :
- Item type "Secure Note" nomme `nitrates-iac age private key (<machine>)`
- Coller le contenu integral de `~/.config/sops/age/keys.txt`

## 2. Passphrase de chiffrement du state Tofu

Pour decoder/encoder le `terraform.tfstate` chiffre, il faut la passphrase commune.

**Si tu rejoins une equipe existante** : recuperer la passphrase via canal securise hors-repo (1Password partage, signal). Ne pas la regenerer toi-meme.

**Si tu setup le repo depuis zero** : la generer une fois pour toutes :

```bash
openssl rand -base64 32
# exemple de sortie : XK9mP3vN7qR2bL5wY8tH4jD6sF1cZ0aE
```

Stocker dans 1Password (Secure Note partagee), puis exporter dans ton shell :

```bash
# dans ~/.config/zsh/secrets.zsh (deja utilise pour SCALINGO_API_TOKEN)
export TF_VAR_encryption_passphrase='<passphrase>'
```

**Note** : le prefixe `TF_VAR_` est important. OpenTofu lit automatiquement `TF_VAR_<name>` et le mappe sur `var.<name>` dans `envs/staging/encryption.tf`. Sans ce prefixe, Tofu ne voit pas la variable.

`source ~/.zshrc`.

## 3. Auth Scalingo

```bash
scalingo login
```

Suit le flow d'auth (browser ou token). Une fois loggue, recuperer un token API depuis le dashboard Scalingo (User > API Tokens), et l'exporter :

```bash
# dans ~/.config/zsh/secrets.zsh
export SCALINGO_API_TOKEN='<token>'
export SCALINGO_REGION='osc-fr1'
```

`source ~/.zshrc`.

Demander a un membre de l'equipe d'ajouter ton compte comme **collaborator** sur l'app Scalingo `nitrates-staging` (manuel cote dashboard pour l'instant).

## 4. Verifier les env vars du shell

Avant de lancer Tofu, tous ces checks doivent retourner OK :

```bash
[ -n "$SCALINGO_API_TOKEN" ]            && echo "SCALINGO_API_TOKEN OK"            || echo "SCALINGO_API_TOKEN MISSING"
[ -n "$SCALINGO_REGION" ]               && echo "SCALINGO_REGION OK"               || echo "SCALINGO_REGION MISSING"
[ -n "$TF_VAR_encryption_passphrase" ]  && echo "TF_VAR_encryption_passphrase OK"  || echo "TF_VAR_encryption_passphrase MISSING"
[ -n "$SOPS_AGE_KEY_FILE" ]             && echo "SOPS_AGE_KEY_FILE OK"             || echo "SOPS_AGE_KEY_FILE MISSING"
```

Si une var manque : retour aux etapes 1-3 ou ajouter dans `~/.config/zsh/secrets.zsh`.

## 5. Cloner et initialiser le repo

```bash
cd ~/Data/betagouv/dev   # ou ton chemin preferentiel
git clone <url-repo-iac> nitrates-iac
cd nitrates-iac/envs/staging

# Telecharge les providers OpenTofu
tofu init
```

Verifier qu'on peut decoder les secrets :

```bash
sops --decrypt secrets.enc.yaml | grep -E '^[a-z_]+:' | sed 's/:.*$/: <set>/'
# Doit afficher 3 lignes <set>. Si une erreur "identity did not match
# any of the recipients" => l'admin SOPS n'a pas encore re-chiffre pour
# ta cle (cf. etape 1).
```

Verifier qu'on peut decoder le state :

```bash
tofu plan
# Doit afficher "No changes" si le state est aligne avec Scalingo. Si
# tu vois "Error: Unable to read encrypted state file", la passphrase
# est probablement fausse ou pas exportee.
```

## 6. Recap fichiers / variables

| Quoi | Ou | Versionne ? |
|---|---|---|
| Cle age **privee** | `~/.config/sops/age/keys.txt` | NON (backup 1Password recommande) |
| Cle age **publique** | `nitrates-iac/.sops.yaml` | OUI (en clair) |
| Passphrase state Tofu | `~/.config/zsh/secrets.zsh` (env var `TF_VAR_encryption_passphrase`) | NON (1Password partage) |
| Token API Scalingo | `~/.config/zsh/secrets.zsh` (env var `SCALINGO_API_TOKEN`) | NON |
| Secrets Django (chiffres) | `nitrates-iac/envs/staging/secrets.enc.yaml` | OUI (chiffre via SOPS) |
| State Tofu (chiffre) | `nitrates-iac/envs/staging/terraform.tfstate` | OUI (chiffre via PBKDF2) |

## En cas de pepin

| Erreur | Cause | Fix |
|---|---|---|
| `sops` : `identity did not match any of the recipients` | Ta pubkey n'est pas dans `.sops.yaml`, ou SOPS_AGE_KEY_FILE pas exporte | Verifier `.sops.yaml`, `echo $SOPS_AGE_KEY_FILE`, `source ~/.zshrc` |
| `tofu plan` : `Unable to read encrypted state file` | Mauvaise passphrase ou pas exportee | `echo $TF_VAR_encryption_passphrase` ; recuperer via 1Password ; source |
| `tofu plan` : `Could not retrieve the list of available versions for provider Scalingo` | Pas reseau ou `tofu init` jamais fait | `tofu init` |
| `scalingo --app X env` : `unauthorized` | `SCALINGO_API_TOKEN` invalide / expire | Regenerer un token cote dashboard Scalingo |
| Tu as expose la cle privee age par erreur (paste publique, log, etc.) | Compromission | Generer une nouvelle cle age + `sops updatekeys` + commit + ROTATION des 3 secrets Django (cf. runbook) |
