#!/bin/bash
# Fail the deployment (and restore the previous container) if the new one
# does not become healthy.
. "$(dirname "$0")/common.sh"

healthy=0
for _ in $(seq 1 30); do
  if curl -fsS -o /dev/null -m 3 http://127.0.0.1/health; then healthy=1; break; fi
  sleep 1
done

if [ "$healthy" = 1 ] && [ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER")" = true ]; then
  log "healthy: $(docker exec "$CONTAINER" nginx -v 2>&1), image $IMAGE_URI"
  exit 0
fi

log "health check failed, rolling back"
docker logs --tail 50 "$CONTAINER" 2>&1 || true
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
if docker inspect "$PREV" >/dev/null 2>&1; then
  docker rename "$PREV" "$CONTAINER"
  docker update --restart unless-stopped "$CONTAINER" >/dev/null
  docker start "$CONTAINER" >/dev/null
  log "restored previous container"
fi
exit 1
