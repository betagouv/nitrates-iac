variable "encryption_passphrase" {
  description = "Passphrase utilisee pour chiffrer le state Tofu (PBKDF2). Doit etre passee via TF_VAR_encryption_passphrase, jamais en .tfvars."
  type        = string
  sensitive   = true
}

terraform {
  encryption {
    key_provider "pbkdf2" "tfstate" {
      passphrase = var.encryption_passphrase
    }

    method "aes_gcm" "tfstate" {
      keys = key_provider.pbkdf2.tfstate
    }

    state {
      method   = method.aes_gcm.tfstate
      enforced = true
    }

    plan {
      method   = method.aes_gcm.tfstate
      enforced = true
    }
  }
}
