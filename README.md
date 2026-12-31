# Terraform modules for AWS

Reusable AWS modules for Terraform. Configure credentials, provider defaults
and the state backend in the calling root.

## S3 state bucket

[The state bucket module](modules/s3-state-bucket/main.tf) provisions one
private, versioned bucket in the region selected by the caller's AWS provider.
Pin the module source to a full commit ID. Pass the exact bucket name.

```hcl
module "state_bucket" {
  source      = "git::ssh://git@github.com/tonypottera24/terraform-aws.git//modules/s3-state-bucket?ref=FULL_COMMIT_ID"
  bucket_name = var.state_bucket_name
}
```

Use `bucket_name` for bucket-level resources and `bucket_arn` for access policies.
The name output depends on versioning so that consumers can use it in lifecycle
rules for noncurrent versions.

The module disables object ACLs, blocks public access, enables SSE-S3, rejects
SSE-C uploads and denies non-TLS client requests. Terraform prevents destruction
while the resource remains declared. Forced deletion is disabled. Version
history consumes storage until removed by a separate retention policy.

Keep account restrictions, provider credentials, tags, backend settings, object
keys, locking and any retention rules in the calling configuration. Configure
the S3 backend separately after the bucket exists. The module owns the bucket
policy and does not grant access to other principals.

## Adopt existing resources

Preserve the bucket name, provider, region and backend. For resources already
in the caller's state, add a `moved` block for each original address. This example
moves the bucket itself.

```hcl
moved {
  from = aws_s3_bucket.state
  to   = module.state_bucket.aws_s3_bucket.state
}
```

Repeat for the ownership controls, public access block, versioning, encryption
configuration and bucket policy. All six module resources use the name `state`.
Update references to use the outputs. Review the plan for address moves only.
Stop if it proposes creating, changing, replacing or deleting resources. After
applying that plan, verify that a fresh plan reports no changes.

## Test

The test root pins Terraform 1.17.2 and the AWS provider 6.73.0. The module
requires the AWS provider 6.70.0 or later. Tests use synthetic inputs and a
mock AWS provider. No credentials are required.

```sh
terraform fmt -check -recursive
terraform init -backend=false -lockfile=readonly
terraform validate
terraform test
```
