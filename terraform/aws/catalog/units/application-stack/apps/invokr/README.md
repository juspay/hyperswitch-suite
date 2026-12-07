# Invokr unit

Reusable AWS application-resources unit, pinned to module `invokr-v0.1.2`.
Proposed unit release tag: `aws/unit/invokr-v0.1.2-v1` (not created here). Unit
tags are the pinned module version followed by `-v<n>`, where `n` increases with
each unit-only release.
Publish the module tag before consuming this unit; then publish the unit tag.
After merge and tagging, a consuming hyperswitch-infra sandbox catalog stack can use:

```hcl
source = "git::https://github.com/juspay/hyperswitch-suite.git//terraform/aws/catalog/units/application-stack/apps/invokr?ref=aws/unit/invokr-v0.1.2-v1"
```

## Prerequisites

- Terragrunt with Stacks `values` support (suite CI uses 1.1.1), Terraform
  >= 1.5.0, and AWS provider >= 6.31, as required by the pinned module.
- A root configuration exposing `locals.region`, `locals.environment.full`,
  and `locals.project_name`, and configuring the AWS provider and state backend.
  The unit includes `_commons/root.hcl` from a parent folder when the stack
  generates one, and otherwise a parent `root.hcl`.
- Applied EKS dependency exporting `cluster_name` and `oidc_provider_arn`.
  Dependency paths are relative to the generated unit directory.
- Helm/Kubernetes deployment managed separately: annotate the configured service
  account with the module's `role_arn`, enable Invokr's KMS mode, and supply
  `AWS_REGION`. Deliver KMS-encrypted bootstrap values to the Kubernetes Secret
  outside Terraform; see the [module documentation](../../../../../modules/application-resources/invokr/README.md).

## Supported Values

| Value | Default / behavior |
| --- | --- |
| `eks_config_path` | `../../eks-01` |
| `service_accounts` | List of `{ namespace, name }` subjects; overrides the single-account defaults below |
| `kubernetes_namespace`, `service_account_name` | Both `invokr`; no environment-specific subjects |
| `role_name` | Module-generated environment/project/application role name |
| `kms` | Released module's KMS object; dedicated key, rotation enabled, single-region by default |
| `is_passive` | `false`; when `true` the unit creates a replica of the primary region's multi-region key instead of an independent key |
| `primary_region` | Required when `is_passive = true`; used to locate the primary region's Invokr unit |
| `primary_invokr_config_path` | `../../../../<primary_region>/application-stack/apps/invokr` |
| `kms.key_arn` | Existing key ARN; disables key creation automatically unless `kms.create` is explicitly set |
| `application_secret.create` | `false`; opt in to an empty Secrets Manager container |
| `application_secret.arn` | `null`; references an existing container, mutually exclusive with creation |
| `application_secret.name` | `<environment>/<project>/invokr`; the container to create, or the externally managed secret to grant read access to |
| `application_secret.enable_read` | `false`; opt in to `GetSecretValue` / `DescribeSecret` for the role on the created, existing, or named secret |
| `application_secret.description`, `application_secret.kms_key_id` | `null`; module description and effective KMS key |
| `application_secret.recovery_window_in_days` | `7` |
| `application_secret.tags`, `tags` | `{}`; additional secret tags / overrides to suite Project, Environment, ManagedBy, Region tags |
| `create_database` | `false`; no VPC dependency or database configuration needed by default |
| `vpc_config_path` | `../../../vpc-network`; used only when database creation is enabled |
| `database_config` | Required when creating a database; accepts the released module's database object except VPC/subnets, which always come from the dependency |

The unit always creates the application IRSA role and enables the module's
`kms:Decrypt` / `kms:DescribeKey` policy, scoped to the effective key ARN.
It attaches no additional IAM policies or AWS trust principals. Secrets Manager
access is off by default; `enable_application_secret_read = true` adds read
access to the single application secret, for a delivery tool that authenticates
with the Invokr service account. With an existing key, its owner must ensure the key
policy permits the generated role to decrypt. `kms.create = false` without an
existing key is invalid for this unit's KMS-enabled application role.

Secrets Manager is optional: creating a container does not create a secret
version or populate values. An external delivery process encrypts bootstrap
values with the effective KMS key and populates/copies them to Kubernetes;
External Secrets Operator needs its own separate permissions unless it uses the
Invokr service account with `application_secret.enable_read`. A secret that is
created outside Terraform (for example with Secrets Manager replication, which
this unit does not configure) is granted by name through
`application_secret.name` and does not have to exist at plan time. No plaintext or
ciphertext secret values belong in unit values or Terraform state.

## Opt-In Database

Set `create_database = true` and supply `database_config.database_name`, engine
version, master username, and a non-empty `cluster_instances` map with an
explicit `instance_class` for every instance. There is no default database
sizing. The unit defaults to RDS-managed master credentials and deletion
protection; caller database settings can override those defaults. Supplying
passwords through Terraform may expose them in state.

Supply either an existing `db_cluster_parameter_group_name` already configured
for `pg_cron`, or a custom parameter group with a matching engine family and
both required parameters. The pinned module validates custom parameter values
and non-empty instance sizing; an existing group's actual settings must be
verified operationally. Example values:

```hcl
create_database = true
database_config = {
  database_name   = "invokr_db"
  engine_version  = "17.9"
  master_username = "invokr_admin"
  cluster_instances = {
    primary = { instance_class = "db.t4g.medium" }
  }
  create_custom_parameter_group = true
  custom_parameter_group_family = "aurora-postgresql17"
  custom_parameter_group_parameters = [
    {
      name         = "shared_preload_libraries"
      value        = "pg_stat_statements,pg_cron"
      apply_method = "pending-reboot"
    },
    {
      name         = "cron.database_name"
      value        = "invokr_db"
      apply_method = "pending-reboot"
    }
  ]
}
```

The VPC dependency must export `vpc_id` and `database_subnet_ids`. Configure
network ingress separately using `database_security_group_id`. Run Invokr SQL
migrations separately to install `pg_cron`; this unit runs no SQL and creates
no PostgreSQL users or grants. Existing databases are used through externally
delivered bootstrap configuration, not a database dependency.

## Shared Database And Regional KMS

For an existing Aurora cluster, keep `create_database = false`. Create the
logical database, application user/grants, and run migrations separately on the
current writer. Supply each deployment's regional connection URL through the
external secret-delivery process; this unit does not read database state.
Configure pg_cron on the shared cluster through its owning database unit, not
through Invokr's optional dedicated database. Verify parameters and recovery in
every region before testing promotion.

KMS ownership is independent of the current Aurora writer. A stack that renders
this unit into several regions passes the same values everywhere, plus its own
`is_passive` and `primary_region`:

```hcl
create_database = false
is_passive      = try(values.is_passive, false)
primary_region  = values.primary_region
kms = {
  multi_region = true
}
```

In the primary region (`is_passive = false`) the unit creates the multi-region
key. `multi_region` must be set when that key is first created; changing it
later replaces the key. In a passive region the unit enables a dependency on the
primary region's Invokr unit and creates a replica of its `kms_key_arn`. The
dependency and the replica are skipped when `kms.key_arn` supplies an existing
key or `kms.create = false`.

To resolve the primary key some other way, leave `is_passive` unset and supply
`kms.create_replica` and `kms.primary_key_arn` directly.

Apply the primary key before its replica. Each regional deployment uses its
local key and IRSA role and sets `AWS_REGION` explicitly. Keep the same Invokr
application encryption key after decrypting bootstrap configuration in either
region so stored database secrets remain readable. Regional database URLs may
differ; deliver and test the appropriate ciphertext for each region.

## Region And Validation Limits

The database object exposes explicit global/replication settings; these require
caller design and are not an automatic passive-region deployment path.

All dependencies use shallow mock/state merging. The mocks let `validate` and
`plan` run before a dependency is applied; an apply requires real dependency
outputs, and a replica key cannot be created from the mock primary key ARN.

Run `terragrunt hcl format --check --diff --file terragrunt.hcl` for formatting
and HCL syntax. This does not evaluate Stacks values, resolve dependencies, or
validate Terraform resources. Full validation requires a generated consuming
stack with real root/values and initialized module/provider dependencies;
run Terragrunt/Terraform validation and review a plan there before applying.

### Application secret configuration

Use one `application_secret` object (replaces the former individual secret inputs):

```hcl
application_secret = {
  create      = true
  name        = "sandbox/hyperswitch/invokr"
  enable_read = true
  replicas = {
    "ap-south-2" = { kms_key_id = "arn:aws:kms:ap-south-2:123456789012:key/replica-key-id" }
  }
}
```

Replicas are created and managed from the primary region. In a regional deployment,
use `application_secret = { arn = "<regional-replica-secret-arn>", enable_read = true }`.
To reference another existing secret, use its ARN with `create = false` (the default).
Each replica's KMS key must belong to its destination region. Removing a replica
entry removes that replica. `force_overwrite_replica_secret` defaults to false.

`enable_read` attaches the module's inline IAM role policy for `GetSecretValue` and
`DescribeSecret` and requires `create_iam_role = true`. Additional permissions can
be supplied through the existing `inline_policies` map, as in other application
modules. For a secret encrypted with a separate customer managed key, include
`kms:Decrypt` on that key in `inline_policies` and authorize the role in its key
policy. The application KMS decryption option covers only the module's effective
KMS key. Secret values remain managed outside Terraform.
