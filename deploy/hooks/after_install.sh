#!/bin/bash
# Pull the image and write the gateway settings from Secrets Manager.
. "$(dirname "$0")/common.sh"

log "pulling $IMAGE_URI"
aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "${IMAGE_URI%%/*}" >/dev/null
docker pull "$IMAGE_URI"

# The secret is a JSON object of env vars (S3_BUCKET_NAME, S3_SERVER, ...).
install -d -m 700 "$ENV_DIR"
tmp=$(mktemp "$ENV_DIR/.env.XXXXXX")
trap 'rm -f "$tmp"' EXIT
aws secretsmanager get-secret-value --region "$AWS_REGION" --secret-id "$SECRET_ID" \
  --query SecretString --output text \
  | jq -r 'to_entries[] | "\(.key)=\(.value)"' > "$tmp"
for v in S3_BUCKET_NAME S3_SERVER S3_SERVER_PORT S3_SERVER_PROTO S3_REGION S3_STYLE AWS_SIGS_VERSION; do
  grep -q "^$v=" "$tmp" || { log "secret $SECRET_ID is missing $v"; exit 1; }
done
chmod 600 "$tmp"
mv "$tmp" "$ENV_FILE"
trap - EXIT
log "settings written to $ENV_FILE"
