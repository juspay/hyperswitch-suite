mock_provider "aws" {
  mock_resource "aws_elasticache_replication_group" {
    defaults = {
      num_node_groups         = 1
      replicas_per_node_group = 0
    }
  }
}

variables {
  environment                      = "test"
  vpc_id                           = "vpc-0123456789abcdef0"
  subnet_ids                       = ["subnet-0123456789abcdef0"]
  elasticache_replication_group_id = "test-regional-valkey"
  is_secondary_region              = true
  global_replication_group_id      = "abcde-test-global"
  multi_az_enabled                 = false
}

run "existing_member_without_explicit_replica_count" {
  command = apply

  assert {
    condition     = aws_elasticache_replication_group.main.replicas_per_node_group == 0
    error_message = "An omitted replica count must preserve the provider's regional count."
  }
}

run "add_local_replica_to_existing_member" {
  command = plan

  variables {
    replicas_per_node_group = 1
  }

  assert {
    condition     = aws_elasticache_replication_group.main.replicas_per_node_group == 1
    error_message = "The global datastore member must use the requested local replica count."
  }

  assert {
    condition     = aws_elasticache_replication_group.main.global_replication_group_id == var.global_replication_group_id
    error_message = "Scaling replicas must preserve global datastore membership."
  }
}
