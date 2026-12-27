#!/usr/bin/env bash
# Refuse a web build whose WEB_AUTH_DOMAIN is not a plain host name: the app would not start with it (app/lib/app/web_auth_domain.dart, the
# same rule). Empty is fine and keeps <project>.firebaseapp.com. The value is public.
set -euo pipefail
domain=$(tr -d '[:space:]' <<<"${WEB_AUTH_DOMAIN:-}")
[ -z "$domain" ] && exit 0
label='[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?'
if [ ${#domain} -gt 253 ] || [[ ! $domain =~ ^($label\.)+[a-z]{2,63}$ ]]; then
  echo "WEB_AUTH_DOMAIN must be a plain host name such as dzeroth.com: no https://, port, path or capitals. It is: $domain" >&2
  exit 1
fi
