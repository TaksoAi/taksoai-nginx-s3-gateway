#!/bin/bash
# Replace whatever publishes :80 with the new image. The old container is
# stopped and kept as $PREV so validate_service.sh can roll back to it.
. "$(dirname "$0")/common.sh"

current=$(docker ps -q --filter publish=80)
docker rm -f "$PREV" >/dev/null 2>&1 || true

if [ -n "$current" ]; then
  # Normally this is $CONTAINER; on the first pipeline deploy it may be a
  # manually started container with another name.
  for id in $current; do docker stop "$id" >/dev/null; done
  first=$(echo "$current" | head -n1)
  log "previous container: $(docker inspect -f '{{.Name}} {{.Config.Image}}' "$first")"
  docker rename "$first" "$PREV"
  docker update --restart=no "$PREV" >/dev/null
fi

# A stopped container can still hold the name.
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true

docker run -d --name "$CONTAINER" --restart unless-stopped \
  --env-file "$ENV_FILE" -p 80:80 "$IMAGE_URI" >/dev/null
log "started $CONTAINER from $IMAGE_URI"
