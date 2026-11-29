#!/usr/bin/env bash
# Формуємо спільний статичний конфіг Traefik для central proxy та Internet-сайта.

write_traefik_static_config() {
    local target="$1" network="$2" email_yaml
    [[ -n "$target" && -n "$network" ]] || die "Не задано шлях або мережу для Traefik"
    mkdir -p "$(dirname -- "$target")"
    email_yaml="$(dotenv_value "$EMAIL")"

    cat > "$target" <<EOF
# Статична конфігурація Traefik; генерується wordpress-stack.sh.
log:
  level: WARN
ping: {}
api:
  dashboard: false
entryPoints:
  web:
    address: ":80"
    http:
      redirections:
        entryPoint:
          to: websecure
          scheme: https
  websecure:
    address: ":443"
providers:
  docker:
    endpoint: "unix:///var/run/docker.sock"
    exposedByDefault: false
    network: $(dotenv_value "$network")
certificatesResolvers:
  letsencrypt:
    acme:
      email: ${email_yaml}
      storage: "/letsencrypt/acme.json"
      httpChallenge:
        entryPoint: web
EOF

    if [[ "$ACME_STAGING" == true ]]; then
        cat >> "$target" <<'EOF'
      caServer: "https://acme-staging-v02.api.letsencrypt.org/directory"
EOF
    fi
    chmod 0644 "$target"
}
