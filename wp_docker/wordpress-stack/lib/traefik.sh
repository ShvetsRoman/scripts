#!/usr/bin/env bash
# Формуємо спільний статичний конфіг Traefik для central proxy та Internet-сайта.
# shellcheck disable=SC2034

write_traefik_static_config() {
    local target="$1" network="$2"
    [[ -n "$target" && -n "$network" ]] || die "Не задано шлях або мережу для Traefik"
    mkdir -p "$(dirname -- "$target")"
    TRAEFIK_NETWORK="$network"
    ACME_CA_SERVER=""
    if [[ "$ACME_STAGING" == true ]]; then
        ACME_CA_SERVER='      caServer: "https://acme-staging-v02.api.letsencrypt.org/directory"'
    fi
    render_template "$ROOT/templates/traefik/traefik.yml" "$target"
    chmod 0644 "$target"
}
