mock_provider "aws" {
  mock_resource "aws_s3_bucket" {
    override_during = plan
    defaults = {
      arn = "arn:aws:s3:::example-state-bucket"
      id  = "example-state-bucket"
    }
  }
}

run "private_recoverable_state" {
  command = plan
  module { source = "./modules/s3-state-bucket" }

  variables {
    bucket_name = "example-state-bucket"
  }

  assert {
    condition = (
      aws_s3_bucket.state.bucket == var.bucket_name &&
      output.bucket_name == var.bucket_name &&
      output.bucket_arn == "arn:aws:s3:::${var.bucket_name}" &&
      !aws_s3_bucket.state.force_destroy &&
      one(aws_s3_bucket_versioning.state.versioning_configuration).status == "Enabled"
    )
    error_message = "Return the selected bucket, retain all versions and prevent forced deletion."
  }

  assert {
    condition = (
      one(aws_s3_bucket_ownership_controls.state.rule).object_ownership == "BucketOwnerEnforced" &&
      aws_s3_bucket_public_access_block.state.block_public_acls &&
      aws_s3_bucket_public_access_block.state.block_public_policy &&
      aws_s3_bucket_public_access_block.state.ignore_public_acls &&
      aws_s3_bucket_public_access_block.state.restrict_public_buckets
    )
    error_message = "Disable object ACLs and block public access."
  }

  assert {
    condition = (
      one(one(aws_s3_bucket_server_side_encryption_configuration.state.rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256" &&
      contains(one(aws_s3_bucket_server_side_encryption_configuration.state.rule).blocked_encryption_types, "SSE-C")
    )
    error_message = "Use S3-managed encryption and reject uploads with customer-provided keys."
  }

  assert {
    condition = anytrue([
      for rule in jsondecode(aws_s3_bucket_policy.state.policy).Statement :
      rule.Effect == "Deny" && rule.Principal == "*" && rule.Action == "s3:*" &&
      rule.Condition.Bool["aws:SecureTransport"] == "false" &&
      rule.Condition.Bool["aws:PrincipalIsAWSService"] == "false" &&
      toset(rule.Resource) == toset([output.bucket_arn, "${output.bucket_arn}/*"])
    ])
    error_message = "Deny non-TLS client access to the bucket and its objects while excluding AWS service principals."
  }
}
