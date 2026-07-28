#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

if ! command -v docker >/dev/null 2>&1; then
  echo "docker is required to deploy this stack."
  exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
  echo "curl is required to smoke test the deployed stack."
  exit 1
fi

if [ -f .env ]; then
  set -a
  . ./.env
  set +a
fi

# Configuration
STACK_NAME="${STACK_NAME:-jmurth-site}"
IMAGE_NAME="${IMAGE_NAME:-jmurth-site}"
SITE_HOST="${SITE_HOST:-jmurth.co.uk}"
SITE_URL="${SITE_URL:-https://$SITE_HOST}"
PAYLOAD_PUBLIC_SITE_URL="${PAYLOAD_PUBLIC_SITE_URL:-$SITE_URL}"
NEXT_PUBLIC_SITE_URL="${NEXT_PUBLIC_SITE_URL:-$PAYLOAD_PUBLIC_SITE_URL}"
HTTP_PORT="${HTTP_PORT:-3333}"
TRAEFIK_DASHBOARD_PORT="${TRAEFIK_DASHBOARD_PORT:-3334}"
TRAEFIK_ROUTER_NAME="${TRAEFIK_ROUTER_NAME:-$STACK_NAME}"
TRAEFIK_SERVICE_NAME="${TRAEFIK_SERVICE_NAME:-$STACK_NAME}"
SKIP_BUILD="${SKIP_BUILD:-false}"
TAG="${TAG:-}"
if [ -z "$TAG" ]; then
  TAG="$(git rev-parse --short HEAD)"
  if [ "$SKIP_BUILD" != "true" ]; then
    TAG="$TAG-$(date -u +%Y%m%d%H%M%S)"
  fi
fi
NEXT_PUBLIC_POSTHOG_PROJECT_TOKEN="${NEXT_PUBLIC_POSTHOG_PROJECT_TOKEN:-}"
DEPLOY_TIMEOUT_SECONDS="${DEPLOY_TIMEOUT_SECONDS:-240}"
HEALTHCHECK_TIMEOUT_SECONDS="${HEALTHCHECK_TIMEOUT_SECONDS:-30}"

: "${PAYLOAD_SECRET:?Set PAYLOAD_SECRET in the environment or .env before deploying.}"

for timeout_value in "$DEPLOY_TIMEOUT_SECONDS" "$HEALTHCHECK_TIMEOUT_SECONDS"; do
  if ! [[ "$timeout_value" =~ ^[1-9][0-9]*$ ]]; then
    echo "Deployment timeouts must be positive whole numbers of seconds."
    exit 1
  fi
done

export IMAGE_NAME
export TAG
export STACK_NAME
export SITE_HOST
export PAYLOAD_SECRET
export PAYLOAD_PUBLIC_SITE_URL
export NEXT_PUBLIC_SITE_URL
export NEXT_PUBLIC_POSTHOG_PROJECT_TOKEN
export HTTP_PORT
export TRAEFIK_DASHBOARD_PORT
export TRAEFIK_ROUTER_NAME
export TRAEFIK_SERVICE_NAME

show_stack_diagnostics() {
  echo "Stack services:"
  docker stack services "$STACK_NAME" || true

  local service_name
  while IFS= read -r service_name; do
    [ -n "$service_name" ] || continue
    echo "Update status for $service_name:"
    docker service inspect \
      --format '{{if .UpdateStatus}}{{.UpdateStatus.State}}: {{.UpdateStatus.Message}}{{else}}none{{end}}' \
      "$service_name" || true
    echo "Recent tasks for $service_name:"
    docker service ps --no-trunc "$service_name" || true
  done < <(docker stack services --format '{{.Name}}' "$STACK_NAME" 2>/dev/null || true)
}

service_converged() {
  local service_name="$1"
  local desired_replicas
  local spec_image
  local task_count=0
  local task_image
  local task_state

  desired_replicas="$(
    docker service inspect \
      --format '{{if .Spec.Mode.Replicated}}{{.Spec.Mode.Replicated.Replicas}}{{end}}' \
      "$service_name" 2>/dev/null
  )" || return 1
  spec_image="$(
    docker service inspect \
      --format '{{.Spec.TaskTemplate.ContainerSpec.Image}}' \
      "$service_name" 2>/dev/null
  )" || return 1

  [[ "$desired_replicas" =~ ^[0-9]+$ ]] || return 1

  while IFS='|' read -r task_image task_state; do
    [ -n "$task_image" ] || continue
    task_count=$((task_count + 1))

    if [ "$task_image" != "$spec_image" ] || [[ "$task_state" != Running* ]]; then
      return 1
    fi
  done < <(
    docker service ps \
      --no-trunc \
      --filter desired-state=running \
      --format '{{.Image}}|{{.CurrentState}}' \
      "$service_name" 2>/dev/null
  )

  [ "$task_count" -eq "$desired_replicas" ]
}

traefik_http_status() {
  local path="$1"

  curl \
    --silent \
    --output /dev/null \
    --write-out '%{http_code}' \
    --max-time 10 \
    --header "Host: $SITE_HOST" \
    "http://127.0.0.1:$HTTP_PORT$path" || true
}

if [ "$SKIP_BUILD" != "true" ]; then
  # Build the new image
  echo "Building new image: $IMAGE_NAME:$TAG"
  docker build \
    --build-arg NEXT_PUBLIC_SITE_URL="$NEXT_PUBLIC_SITE_URL" \
    --build-arg PAYLOAD_PUBLIC_SITE_URL="$PAYLOAD_PUBLIC_SITE_URL" \
    --build-arg NEXT_PUBLIC_POSTHOG_PROJECT_TOKEN="$NEXT_PUBLIC_POSTHOG_PROJECT_TOKEN" \
    -t "$IMAGE_NAME:$TAG" .
  docker tag "$IMAGE_NAME:$TAG" "$IMAGE_NAME:latest"
else
  echo "Skipping image build; deploying existing image: $IMAGE_NAME:$TAG"
fi

service_names=(
  "${STACK_NAME}_nextjs-app"
  "${STACK_NAME}_mongodb"
  "${STACK_NAME}_traefik"
)
app_service_name="${STACK_NAME}_nextjs-app"
expected_app_image="$IMAGE_NAME:$TAG"
previous_service_versions=()
for service_name in "${service_names[@]}"; do
  previous_service_versions+=("$(
    docker service inspect \
      --format '{{.Version.Index}}' \
      "$service_name" 2>/dev/null || true
  )")
done

# Update the stack with zero downtime
echo "Deploying stack: $STACK_NAME"
if ! docker stack deploy \
    --compose-file docker-stack.yml \
    --with-registry-auth \
    --resolve-image never \
    "$STACK_NAME"; then
  echo "Docker rejected the stack deployment."
  show_stack_diagnostics
  exit 1
fi

current_app_version="$(
  docker service inspect \
    --format '{{.Version.Index}}' \
    "$app_service_name" 2>/dev/null || true
)"
if [ "$SKIP_BUILD" != "true" ] &&
  [ -n "${previous_service_versions[0]}" ] &&
  [ "$current_app_version" = "${previous_service_versions[0]}" ]; then
  echo "App image reference is unchanged; forcing the rebuilt task to update."
  if ! docker service update --detach --force "$app_service_name"; then
    echo "Docker rejected the forced app task update."
    show_stack_diagnostics
    exit 1
  fi
fi

echo "Waiting up to ${DEPLOY_TIMEOUT_SECONDS}s for stack services to converge..."
deploy_deadline=$((SECONDS + DEPLOY_TIMEOUT_SECONDS))
deployment_converged=false
deployment_failed=false

while [ "$SECONDS" -lt "$deploy_deadline" ]; do
  app_spec_image="$(
    docker service inspect \
      --format '{{.Spec.TaskTemplate.ContainerSpec.Image}}' \
      "$app_service_name" 2>/dev/null || true
  )"
  all_services_converged=true

  if [ "$app_spec_image" != "$expected_app_image" ]; then
    all_services_converged=false
  fi

  for service_index in "${!service_names[@]}"; do
    service_name="${service_names[$service_index]}"
    if ! service_converged "$service_name"; then
      all_services_converged=false
    fi

    previous_service_version="${previous_service_versions[$service_index]}"
    current_service_version="$(
      docker service inspect \
        --format '{{.Version.Index}}' \
        "$service_name" 2>/dev/null || true
    )"

    if [ -n "$previous_service_version" ] && [ "$current_service_version" != "$previous_service_version" ]; then
      service_update_state="$(
        docker service inspect \
          --format '{{if .UpdateStatus}}{{.UpdateStatus.State}}{{end}}' \
          "$service_name" 2>/dev/null || true
      )"
      case "$service_update_state" in
        completed)
          ;;
        paused|rollback_started|rollback_paused|rollback_completed)
          echo "$service_name update entered terminal state: $service_update_state."
          deployment_failed=true
          all_services_converged=false
          break
          ;;
        *)
          all_services_converged=false
          ;;
      esac
    fi
  done

  if [ "$deployment_failed" = "true" ]; then
    break
  fi

  if [ "$all_services_converged" = "true" ]; then
    deployment_converged=true
    break
  fi

  sleep 5
done

if [ "$deployment_converged" != "true" ]; then
  if [ "$deployment_failed" != "true" ]; then
    echo "Deployment did not converge within ${DEPLOY_TIMEOUT_SECONDS}s."
  fi
  show_stack_diagnostics
  exit 1
fi

echo "Smoke testing the health endpoint through Traefik..."
healthcheck_deadline=$((SECONDS + HEALTHCHECK_TIMEOUT_SECONDS))
healthcheck_status="000"
healthcheck_ready=false

while [ "$SECONDS" -lt "$healthcheck_deadline" ]; do
  healthcheck_status="$(traefik_http_status "/api/health")"

  if [[ "$healthcheck_status" =~ ^2[0-9][0-9]$ ]]; then
    echo "Health endpoint returned HTTP $healthcheck_status."
    healthcheck_ready=true
    break
  fi

  sleep 2
done

if [ "$healthcheck_ready" != "true" ]; then
  echo "Health endpoint did not become ready within ${HEALTHCHECK_TIMEOUT_SECONDS}s (last HTTP status: $healthcheck_status)."
  show_stack_diagnostics
  exit 1
fi

echo "Smoke testing public, admin, and Payload routes..."
smoke_test_paths=(
  "/"
  "/admin"
  "/admin/login"
  "/posts"
  "/projects"
  "/api/pages?limit=1"
)

for smoke_test_path in "${smoke_test_paths[@]}"; do
  smoke_test_status="$(traefik_http_status "$smoke_test_path")"
  if [[ ! "$smoke_test_status" =~ ^2[0-9][0-9]$ ]] &&
    { [ "$smoke_test_path" != "/admin" ] || [[ ! "$smoke_test_status" =~ ^3[0-9][0-9]$ ]]; }; then
    echo "Smoke test failed for $smoke_test_path (HTTP $smoke_test_status)."
    show_stack_diagnostics
    exit 1
  fi
  echo "$smoke_test_path returned HTTP $smoke_test_status."
done

docker stack services "$STACK_NAME"
echo "Deployment converged successfully."
