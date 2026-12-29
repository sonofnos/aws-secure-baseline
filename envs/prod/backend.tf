# State lives in S3, in the prod account, with locking through a lock file in
# the bucket (Terraform 1.10 and later). Create the bucket once by hand with
# versioning and encryption on, then fill in these values.
terraform {
  required_version = ">= 1.10"

  backend "s3" {
    bucket       = "REPLACE-ME-prod-tfstate"
    key          = "platform/terraform.tfstate"
    region       = "eu-west-1"
    encrypt      = true
    use_lockfile = true
  }
}
