#!/usr/bin/env bash
# Read the Zot push password from SSM and log in to registry.arcanist.xyz.
# The password is a SecureString; it is masked before anything else can print it, and it is
# passed to `docker login` on stdin. GitHub Free private repos cannot use org secrets, so the
# password lives in SSM and is read with the same OIDC role that already pushes to ECR.
#
# The self-hosted runners are not assumed to have the AWS CLI. If `aws` is missing, this falls
# back to the official AWS CLI container image, which needs Docker (already required to build).
#
# Env:
#   PUSH_ZOT              true/false (default true)
#   ZOT_USERNAME          registry user (default ci)
#   ZOT_SSM_PARAMETER     SecureString name (default /k3s/zot/ci-password)
#   ZOT_REGISTRY          default registry.arcanist.xyz
#   AWS_REGION            default us-east-1
#   AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_SESSION_TOKEN  from configure-aws-credentials
set -euo pipefail

PUSH_ZOT=${PUSH_ZOT:-true}
if [ "$PUSH_ZOT" != true ]; then
  exit 0
fi

ZOT_USERNAME=${ZOT_USERNAME:-ci}
ZOT_SSM_PARAMETER=${ZOT_SSM_PARAMETER:-/k3s/zot/ci-password}
ZOT_REGISTRY=${ZOT_REGISTRY:-registry.arcanist.xyz}
AWS_REGION=${AWS_REGION:-us-east-1}
AWS_CLI_IMAGE=${AWS_CLI_IMAGE:-public.ecr.aws/aws-cli/aws-cli:2.27.49}

if [ -z "$ZOT_USERNAME" ]; then
  echo "::error::zot_username is empty. Leave it unset to use the default user ci."
  exit 1
fi
if [ -z "$ZOT_SSM_PARAMETER" ]; then
  echo "::error::zot_ssm_parameter is empty. Leave it unset to use /k3s/zot/ci-password."
  exit 1
fi

fetch_password() {
  if command -v aws >/dev/null 2>&1; then
    aws ssm get-parameter \
      --name "$ZOT_SSM_PARAMETER" \
      --with-decryption \
      --query Parameter.Value \
      --output text \
      --region "$AWS_REGION"
    return
  fi

  if ! command -v docker >/dev/null 2>&1; then
    echo "::error::Neither the AWS CLI nor Docker is on this runner, so SSM parameter ${ZOT_SSM_PARAMETER} cannot be read." >&2
    exit 1
  fi

  # Official AWS CLI image: the entrypoint is already `aws`. Pass the OIDC session through;
  # do not print the environment.
  local docker_args=(run --rm)
  [ -n "${AWS_ACCESS_KEY_ID:-}" ] && docker_args+=(-e AWS_ACCESS_KEY_ID)
  [ -n "${AWS_SECRET_ACCESS_KEY:-}" ] && docker_args+=(-e AWS_SECRET_ACCESS_KEY)
  [ -n "${AWS_SESSION_TOKEN:-}" ] && docker_args+=(-e AWS_SESSION_TOKEN)
  docker_args+=(-e "AWS_REGION=${AWS_REGION}" -e "AWS_DEFAULT_REGION=${AWS_REGION}")
  if [ -d "${HOME:-}/.aws" ]; then
    docker_args+=(-v "${HOME}/.aws:/root/.aws:ro")
  fi
  docker "${docker_args[@]}" "$AWS_CLI_IMAGE" \
    ssm get-parameter \
    --name "$ZOT_SSM_PARAMETER" \
    --with-decryption \
    --query Parameter.Value \
    --output text \
    --region "$AWS_REGION"
}

if ! password=$(fetch_password); then
  echo "::error::Could not read SSM SecureString ${ZOT_SSM_PARAMETER}. The ECR GitHub Actions role needs ssm:GetParameter on that one parameter (infra Terraform, separate PR)."
  exit 1
fi

if [ -z "$password" ]; then
  echo "::error::SSM SecureString ${ZOT_SSM_PARAMETER} is empty."
  exit 1
fi

# Mask immediately, including each line of a multi-line value, before login or any other output.
echo "::add-mask::${password}"
while IFS= read -r line; do
  [ -n "$line" ] && echo "::add-mask::${line}"
done <<< "$password"

if ! command -v docker >/dev/null 2>&1; then
  echo "::error::Docker is required to log in to ${ZOT_REGISTRY}."
  exit 1
fi

printf '%s' "$password" | docker login "$ZOT_REGISTRY" --username "$ZOT_USERNAME" --password-stdin
