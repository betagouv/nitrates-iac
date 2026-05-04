# Gestion des secrets

Deux usages distincts, deux mecanismes :

| Usage | Mecanisme | Cle | Stockage |
|---|---|---|---|
| Secrets d'input (env vars Django sensibles) | **SOPS + age** | Cle age locale `~/.config/sops/age/keys.txt` | Fichier `secrets.enc.yaml` chiffre, commite dans git |
| Chiffrement du `terraform.tfstate` | **OpenTofu native state encryption (PBKDF2)** | Passphrase via env var `TF_ENCRYPTION_PASSPHRASE` | `terraform.tfstate` chiffre commite dans git |

Pourquoi 2 mecanismes : age/SOPS gerent un format YAML editable (les secrets evoluent), PBKDF2 gere du binaire (le state). Tenter de tout faire avec une seule cle complique le tooling sans benefice. La cle age ET la passphrase doivent etre transmises hors-repo aux nouveaux devs (canal securise type 1Password, signal).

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

### Editer un secret

```bash
sops envs/staging/secrets.enc.yaml
# Le fichier s'ouvre dechiffre dans $EDITOR, sauvegarde => re-chiffre.
```

### Onboarder un nouveau dev

1. Le nouveau dev genere sa cle age et te transmet sa pubkey.
2. Tu l'ajoutes dans `.sops.yaml` (champ `age`).
3. Tu re-chiffres le fichier pour qu'il soit lisible par les deux cles :
   ```bash
   sops updatekeys envs/staging/secrets.enc.yaml
   ```
4. Commit + push.

### Off-boarder un dev

1. Retirer sa pubkey de `.sops.yaml`.
2. `sops updatekeys envs/staging/secrets.enc.yaml`.
3. **Rotation des secrets** : le dev partant a deja vu les valeurs en clair a un moment, donc :
   ```bash
   # Generer de nouvelles valeurs et les pusher via tofu apply
   sops envs/staging/secrets.enc.yaml
   tofu apply
   ```

## OpenTofu state encryption (PBKDF2)

### Premier setup

Choisir une passphrase forte (≥ 24 caracteres), la stocker hors-repo (1Password, equivalent).

```bash
export TF_ENCRYPTION_PASSPHRASE="<la passphrase>"
```

A mettre dans un fichier shell non commite type `~/.config/zsh/secrets.zsh`, ou a exporter manuellement avant chaque session Tofu.

### Verifier que le state est chiffre

Apres un `tofu apply`, le fichier `envs/staging/terraform.tfstate` doit etre du JSON contenant un champ `encrypted_data` (et **pas** des resources lisibles en clair). Pour verifier :

```bash
head -c 200 envs/staging/terraform.tfstate
# Doit afficher du JSON chiffre, pas des noms de resources Scalingo.
```

### Rotation de la passphrase

1. `unset TF_ENCRYPTION_PASSPHRASE`
2. Editer temporairement `envs/staging/encryption.tf` pour passer en mode `fallback` qui supporte ancienne + nouvelle passphrase.
3. `export TF_ENCRYPTION_PASSPHRASE_OLD=...; export TF_ENCRYPTION_PASSPHRASE=...`
4. `tofu apply -refresh-only` re-chiffre le state avec la nouvelle.
5. Retirer la config fallback, commiter.

Voir la [doc OpenTofu](https://opentofu.org/docs/language/state/encryption/#key-rotation) pour le detail du fallback.

## Ce qu'il NE faut JAMAIS faire

- Commiter `~/.config/sops/age/keys.txt` (la privkey age).
- Commiter `.tfvars` non chiffre contenant des secrets.
- Mettre `TF_ENCRYPTION_PASSPHRASE` dans un fichier commite.
- Faire `tofu output` sur une variable sensitive sans `-raw` ou redirection (la valeur s'affiche).
- Lancer `sops decrypt > secrets.dec.yaml` puis oublier le fichier (il est gitignore mais pas le commit).
