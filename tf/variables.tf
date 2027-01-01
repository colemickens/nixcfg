variable "github_app" {
  description = "GitHub App used to register runners. key_base64 is the output of `base64 -i app.private-key.pem`."
  type = object({
    id         = string
    key_base64 = string
  })
  sensitive = true
}

variable "aws_region" {
  description = "AWS region. Zones `a` and `b` must exist in it."
  type        = string
}

variable "prefix" {
  description = "Prefix for resource and runner names."
  type        = string
  default     = "nixcfg-gha"
}
