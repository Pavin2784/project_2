#!/usr/bin/env bash
# Creates the Kubernetes Secret "techstore-secrets" directly in the cluster.
# Real passwords never go into Git. Run this ONCE on the EC2 server (where kubectl works).
#
#   ./scripts/create-secrets.sh            # asks for the admin password, generates the rest
#   ./scripts/create-secrets.sh --force    # replace an existing Secret (see warning below)
#
# WARNING: MySQL stores its password inside the persistent volume the first time it starts.
# Replacing the Secret later does NOT change the password MySQL already uses.
set -euo pipefail

SECRET_NAME="techstore-secrets"
FORCE="${1:-}"

command -v kubectl >/dev/null || { echo "kubectl not found"; exit 1; }

if kubectl get secret "$SECRET_NAME" >/dev/null 2>&1 && [ "$FORCE" != "--force" ]; then
  echo "Secret '$SECRET_NAME' already exists. Nothing changed."
  echo "Use --force only if you also plan to wipe the MySQL volume."
  exit 0
fi

ADMIN_USER="${ADMIN_USERNAME:-admin}"
ADMIN_EMAIL="${ADMIN_EMAIL:-admin@example.com}"
ADMIN_PASS="${ADMIN_PASSWORD:-}"
if [ -z "$ADMIN_PASS" ]; then
  read -r -s -p "Choose a password for the website admin user '$ADMIN_USER' (min 8 chars): " ADMIN_PASS; echo
fi
[ "${#ADMIN_PASS}" -ge 8 ] || { echo "Admin password must be at least 8 characters."; exit 1; }

rand() { openssl rand -hex "$1"; }

ENV_FILE="$(mktemp)"
trap 'rm -f "$ENV_FILE"' EXIT
chmod 600 "$ENV_FILE"
cat > "$ENV_FILE" <<EOT
MYSQL_ROOT_PASSWORD=$(rand 16)
MYSQL_DATABASE=techstore_db
MYSQL_USER=techstore_user
MYSQL_PASSWORD=$(rand 16)
DJANGO_SECRET_KEY=$(rand 32)
DJANGO_SUPERUSER_USERNAME=$ADMIN_USER
DJANGO_SUPERUSER_EMAIL=$ADMIN_EMAIL
DJANGO_SUPERUSER_PASSWORD=$ADMIN_PASS
EOT

kubectl create secret generic "$SECRET_NAME" --from-env-file="$ENV_FILE" --dry-run=client -o yaml | kubectl apply -f -
echo "Secret '$SECRET_NAME' is ready."
