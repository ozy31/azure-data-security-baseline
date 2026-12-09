terraform {
  required_version = ">= 1.9"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.81"
    }
  }
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy = false # never purge keys from Terraform
    }
  }

  # Shared keys are disabled on storage, so the provider must use Entra ID
  # for data-plane calls too.
  storage_use_azuread = true
}
