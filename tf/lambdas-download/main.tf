# Fetches the prebuilt lambda zips into this directory. Apply before ../
module "lambdas" {
  source  = "github-aws-runners/github-runner/aws//modules/download-lambda"
  version = "8.1.2"

  lambdas = [
    for name in ["webhook", "runners", "runner-binaries-syncer"] : {
      name = name
      tag  = "v8.1.2"
    }
  ]
}
