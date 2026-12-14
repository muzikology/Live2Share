#!/usr/bin/env bash
set -euo pipefail

REPO=$(gh repo view --json nameWithOwner -q .nameWithOwner) || {
  echo "Failed to detect repo. Ensure 'gh' CLI is installed and you are in a git repo." >&2
  exit 1
}

SECRETS=(
  SMTP_HOST
  SMTP_PORT
  SMTP_USER
  SMTP_PASS
  FROM_EMAIL
  TEST_SMTP_TO
  GCP_SA_KEY
  GCP_PROJECT_ID
  GCP_REGION
  CLOUD_RUN_SERVICE
  STAGING_HOST
  STAGING_USER
  STAGING_PATH
  STAGING_SSH_PRIVATE_KEY
)

echo "This script will add or update repository secrets in $REPO using gh CLI."
echo "You will be prompted for each secret; leave blank to skip."

for name in "${SECRETS[@]}"; do
  printf "%s: " "$name"
  # read secret silently
  if [ -t 0 ]; then
    # interactive
    read -rs value
    echo
  else
    # non-interactive, try env
    value="${!name:-}"
  fi

  if [ -z "${value}" ]; then
    echo "Skipping $name"
    continue
  fi

  echo "Setting secret $name..."
  # Use gh to set secret body
  echo -n "$value" | gh secret set "$name" --repo "$REPO" --body -
done

echo "Done. Verify secrets via: gh secret list --repo $REPO"
