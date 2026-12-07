#!/bin/sh
set -eu
# Validate before contacting any service. Never print secret values.
: "${PHX_HOST:?}" "${DATABASE_URL:?}" "${SECRET_KEY_BASE:?}" "${DATA_ENCRYPTION_KEY:?}"
: "${OKTA_ISSUER:?}" "${OAUTH_CLIENT_ID:?}" "${OAUTH_CLIENT_SECRET:?}"
: "${MICROSOFT_TENANT_ID:?}" "${OUTLOOK_CLIENT_ID:?}" "${OUTLOOK_CLIENT_SECRET:?}" "${OUTLOOK_STATE_SECRET:?}"
: "${SMTP_USERNAME:?}" "${SMTP_PASSWORD:?}" "${EMAIL_FROM_ADDRESS:?}"
: "${R2_ACCOUNT_ID:?}" "${R2_BUCKET:?}" "${R2_ACCESS_KEY_ID:?}" "${R2_SECRET_ACCESS_KEY:?}"
printf '%s\n' "$MICROSOFT_TENANT_ID" | grep -Exq '[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}' || exit 2
printf '%s\n' "$R2_ACCOUNT_ID" | grep -Exq '[[:xdigit:]]{32}' || exit 2
printf '%s\n' "$R2_BUCKET" | grep -Exq '[a-z0-9][a-z0-9-]{1,61}[a-z0-9]' || exit 2
case "$DATABASE_URL" in postgres://*|postgresql://*) ;; *) exit 2 ;; esac
case "$OKTA_ISSUER" in https://*) ;; *) exit 2 ;; esac
export OKTA_ISSUER="${OKTA_ISSUER%/}"
case "${OKTA_ISSUER#https://}" in
  */*) endpoints="$OKTA_ISSUER/v1" ;;
  *) endpoints="$OKTA_ISSUER/oauth2/v1" ;;
esac
export OAUTH_AUTHORIZE_URL="$endpoints/authorize" OAUTH_TOKEN_URL="$endpoints/token"
export OAUTH_USERINFO_URL="$endpoints/userinfo" OKTA_KEYS_URL="$endpoints/keys"
export ENABLE_OAUTH_AUTH=true ENABLE_GOOGLE_AUTH=false ENABLE_GITHUB_AUTH=false PASSWORD_AUTH_ENABLED=false
export OAUTH_SCOPE="openid email profile" OAUTH_EMAIL_VERIFIED_CLAIM=require OAUTH_ALLOW_ID_FALLBACK=false
export EMAIL_ADAPTER=smtp DATABASE_SSL=true
if [ -n "${SUPABASE_CA_PEM:-}" ]; then
  umask 077
  printf '%s\n' "$SUPABASE_CA_PEM" > /tmp/supabase-ca.pem
  export DATABASE_SSL_CACERT_FILE=/tmp/supabase-ca.pem
fi
export RCLONE_CONFIG_R2_TYPE=s3 RCLONE_CONFIG_R2_PROVIDER=Cloudflare RCLONE_CONFIG_R2_REGION=auto
export RCLONE_CONFIG_R2_ENDPOINT="https://$R2_ACCOUNT_ID.r2.cloudflarestorage.com"
export RCLONE_CONFIG_R2_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID" RCLONE_CONFIG_R2_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY"
export RCLONE_CONFIG_R2_NO_CHECK_BUCKET=true
rclone sync --transfers 2 "r2:$R2_BUCKET" /app/data/uploads
/app/bin/tymeslot eval 'Tymeslot.Release.migrate()'
exec /app/bin/tymeslot start
