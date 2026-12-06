#!/bin/bash
# Shared settings for the CodeDeploy hooks. Sourced, not executed.
set -euo pipefail

HOOK_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# Written by buildspec.yml: IMAGE_URI, DEPLOY_ENV, AWS_REGION, SECRET_ID
# shellcheck disable=SC1091
. "$HOOK_DIR/../image.env"

CONTAINER=s3-gateway          # live container, publishes :80
PREV=s3-gateway-prev          # previous container, kept stopped for rollback
ENV_DIR=/etc/nginx-s3-gateway
ENV_FILE=$ENV_DIR/$DEPLOY_ENV.env

log() { echo "[nginx-s3-gateway][${LIFECYCLE_EVENT:-hook}] $*"; }
