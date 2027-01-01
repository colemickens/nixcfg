# AWS GitHub Actions runners

Ephemeral x64 and arm64 spot runners (32 vCPU / 128 GB) for `colemickens/nixcfg`, using
[terraform-aws-github-runner](https://github.com/github-aws-runners/terraform-aws-github-runner)
with OpenTofu.

1. Get `tofu` from the flake's nixpkgs:

   ```sh
   nix shell ..#pkgs.aarch64-darwin.opentofu
   ```

2. [Create a GitHub App](https://github.com/settings/apps/new) with its webhook
   disabled and these repository permissions: Actions (read), Checks (read),
   Metadata (read), Administration (read and write). Generate a private key.

3. `cp terraform.tfvars.example terraform.tfvars` and fill it in.

4. Download the lambdas, then deploy with AWS credentials in the environment:

   ```sh
   tofu -chdir=lambdas-download init
   tofu -chdir=lambdas-download apply
   tofu init
   tofu apply
   ```

5. In the GitHub App, check that the webhook is active and its URL matches
   `tofu output webhook_endpoint` (secret: `tofu output -raw webhook_secret`).
   Subscribe to the "Workflow job" event, then install the App on the repo.

6. In a workflow, use `runs-on: aws-spot-x64` or `runs-on: aws-spot-arm64`, with
   no other labels.

With both pools full (2 runners each) this needs 128 vCPUs of the EC2 quota "All
Standard (A, C, D, H, I, M, R, T, Z) Spot Instance Requests".

State is local and holds the App's private key in plain text. It is gitignored;
don't commit it.
