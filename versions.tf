terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.67" # required by terraform-aws-modules/sns/aws v7.x
    }
  }

  required_version = "~> 1.14"
}
