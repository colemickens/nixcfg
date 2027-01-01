# Based on examples/multi-runner from
# https://github.com/github-aws-runners/terraform-aws-github-runner

resource "random_id" "webhook_secret" {
  byte_length = 20
}

locals {
  # One pool per architecture. All sizes are 32 vCPU / 128 GB; several types per
  # pool gives spot more places to find capacity.
  runner_pools = {
    x64   = ["m7a.8xlarge", "m7i.8xlarge", "m6a.8xlarge"]
    arm64 = ["m8g.8xlarge", "m7g.8xlarge"]
  }
}

module "runners" {
  source = "github-aws-runners/github-runner/aws//modules/multi-runner"
  # keep in sync with webhook_github_app below and lambdas-download/main.tf
  version = "8.1.2"

  aws_region = var.aws_region
  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets
  prefix     = var.prefix

  github_app = {
    id             = var.github_app.id
    key_base64     = var.github_app.key_base64
    webhook_secret = random_id.webhook_secret.hex
  }

  webhook_lambda_zip                = "${path.module}/lambdas-download/webhook.zip"
  runners_lambda_zip                = "${path.module}/lambdas-download/runners.zip"
  runner_binaries_syncer_lambda_zip = "${path.module}/lambdas-download/runner-binaries-syncer.zip"

  repository_white_list = ["colemickens/nixcfg"]

  multi_runner_config = {
    for arch, instance_types in local.runner_pools : "linux-${arch}" => {
      matcherConfig = {
        labelMatchers           = [["aws-spot-${arch}"]]
        bidirectionalLabelMatch = true
      }
      runner_config = {
        runner_os           = "linux"
        runner_architecture = arch
        runner_extra_labels = ["aws-spot-${arch}"]
        # Drop self-hosted/linux/<arch>, so these runners can't take jobs meant
        # for other self-hosted runners.
        runner_disable_default_labels = true
        runner_name_prefix            = "${var.prefix}-${arch}_"
        runners_maximum_count         = 2

        instance_types = instance_types
        # Weighs interruption risk as well as price.
        instance_allocation_strategy = "price-capacity-optimized"
        block_device_mappings        = [{ volume_size = 200 }]

        # Repo-level: colemickens is a user account, not an organization.
        enable_organization_runners = false
        # The repo is public, so never reuse an instance between jobs.
        enable_ephemeral_runners = true

        # Account-wide role, so only one pool may create it. Set to false if
        # the account already has AWSServiceRoleForEC2Spot.
        create_service_linked_role_spot = arch == "x64"
      }
    }
  }

  eventbridge = {
    enable = false
  }
}

# Points the GitHub App's webhook at the endpoint, using the local `gh`.
module "webhook_github_app" {
  source  = "github-aws-runners/github-runner/aws//modules/webhook-github-app"
  version = "8.1.2"

  github_app = {
    id             = var.github_app.id
    key_base64     = var.github_app.key_base64
    webhook_secret = random_id.webhook_secret.hex
  }
  webhook_endpoint = module.runners.webhook.endpoint

  depends_on = [module.runners]
}
