# Graph Report - wordpress-stack  (2026-11-24)

## Corpus Check
- Corpus is ~7,471 words - fits in a single context window. You may not need a graph.

## Summary
- 246 nodes · 309 edges · 25 communities (17 shown, 8 thin omitted)
- Extraction: 95% EXTRACTED · 5% INFERRED · 0% AMBIGUOUS · INFERRED: 16 edges (avg confidence: 0.86)
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Installer concepts and modes
- Compose network topology
- Site environment variables
- Database service config
- WordPress and Nginx services
- Redis cache service
- WP-CLI install script
- Traefik reverse proxy config
- Common shell helpers
- Compose healthchecks
- Compose logging options
- WordPress file rendering
- Docker network validation
- Installation and secrets
- Proxy generation and startup
- CLI argument parsing
- Host integrations
- Configuration validation
- Installation summary
- Main installer entry point
- Database backup script
- Site healthcheck script
- Nginx log rotation
- Backup restore script
- Configuration tests

## God Nodes (most connected - your core abstractions)
1. `environment` - 18 edges
2. `redis` - 14 edges
3. `traefik` - 13 edges
4. `nginx` - 13 edges
5. `WordPress Stack README` - 13 edges
6. `wordpress` - 12 edges
7. `wpcli` - 12 edges
8. `db` - 12 edges
9. `environment` - 10 edges
10. `WordPress Stack Configurations README` - 9 edges

## Surprising Connections (you probably didn't know these)
- `Three Config Layers (defaults, profiles, sites)` --semantically_similar_to--> `Configuration Precedence defaults to profile to site to CLI`  [INFERRED] [semantically similar]
  configs/README.md → README.md
- `Secrets Must Not Live in Config Files` --semantically_similar_to--> `Random Secret Generation in Private .env (0600)`  [INFERRED] [semantically similar]
  configs/README.md → README.md
- `Site Make Target Interface` --semantically_similar_to--> `Make-based Post-install Management`  [INFERRED] [semantically similar]
  templates/README-site.md → README.md
- `DB Backup Excludes data/wordpress` --semantically_similar_to--> `Backup Scope: SQL Dump plus data/wordpress`  [INFERRED] [semantically similar]
  templates/README-site.md → README.md
- `Do Not Share or Commit .env` --semantically_similar_to--> `Secrets Must Not Live in Config Files`  [INFERRED] [semantically similar]
  templates/README-site.md → configs/README.md

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Configuration Resolution Pipeline** — readme_config_precedence, configs_readme_config_layers, readme_config_as_data, configs_readme_unknown_key_rejection, readme_installer [EXTRACTED 1.00]
- **Public TLS Ingress with Traefik and ACME** — readme_internet_mode, readme_traefik, readme_central_traefik_proxy, readme_acme_certificates, readme_proxy_network, readme_acme_staging_migration [EXTRACTED 1.00]
- **Optional Hardening and Caching Features** — readme_redis_object_cache, readme_cron_backups, readme_fail2ban_jail, readme_log_rotation, configs_readme_component_toggle_keys [INFERRED 0.85]

## Communities (25 total, 8 thin omitted)

### Community 0 - "Installer concepts and modes"
Cohesion: 0.08
Nodes (29): Mode and ACME Keys, Optional Component Toggle Keys, Three Config Layers (defaults, profiles, sites), WordPress Stack Configurations README, Image Keys (WORDPRESS_IMAGE and friends), Network and Proxy Keys, Resource Limit Keys, Content Seeding Keys (WORDPRESS_LANG/THEMES/PLUGINS) (+21 more)

### Community 1 - "Compose network topology"
Cohesion: 0.07
Nodes (30): driver, subnet, condition, db, driver, ipam, config, networks (+22 more)

### Community 2 - "Site environment variables"
Cohesion: 0.11
Nodes (22): DEPLOY_MODE, INSTALL_FORCE, INSTALL_UPDATE_ADMIN_PASSWORD, SITE_DOMAIN, WORDPRESS_ADMIN_EMAIL, WORDPRESS_ADMIN_PASSWORD, WORDPRESS_ADMIN_USER, WORDPRESS_CONFIG_EXTRA (+14 more)

### Community 3 - "Database service config"
Cohesion: 0.14
Nodes (14): command, environment, image, mem_limit, networks, pids_limit, restart, security_opt (+6 more)

### Community 4 - "WordPress and Nginx services"
Cohesion: 0.15
Nodes (13): wordpress, depends_on, image, mem_limit, networks, pids_limit, read_only, restart (+5 more)

### Community 5 - "Redis cache service"
Cohesion: 0.15
Nodes (13): REDIS_PASSWORD, command, environment, image, mem_limit, networks, pids_limit, profiles (+5 more)

### Community 6 - "WP-CLI install script"
Cohesion: 0.27
Nodes (11): configure_redis(), install_core(), install_language(), install_plugins(), install_themes(), wp-install.sh script, SITE_ROOT, update_admin_password() (+3 more)

### Community 7 - "Traefik reverse proxy config"
Cohesion: 0.18
Nodes (11): traefik, command, image, mem_limit, networks, pids_limit, ports, profiles (+3 more)

### Community 8 - "Common shell helpers"
Cohesion: 0.24
Nodes (4): die(), load_config(), log(), common.sh script

### Community 9 - "Compose healthchecks"
Cohesion: 0.47
Nodes (10): healthcheck, interval, retries, start_period, test, timeout, healthcheck, healthcheck (+2 more)

### Community 10 - "Compose logging options"
Cohesion: 0.31
Nodes (10): logging, driver, options, logging, max-file, max-size, logging, logging (+2 more)

### Community 11 - "WordPress file rendering"
Cohesion: 0.36
Nodes (5): render_site_files(), wordpress.sh script, write_site_compose_override(), write_site_env(), write_site_files()

### Community 12 - "Docker network validation"
Cohesion: 0.33
Nodes (3): docker.sh script, valid_cidr(), validate_networks()

### Community 13 - "Installation and secrets"
Cohesion: 0.48
Nodes (6): create_or_preserve_secrets(), load_existing_site(), prepare_installation(), prepare_site_directories(), resolve_install_path(), project.sh script

### Community 14 - "Proxy generation and startup"
Cohesion: 0.40
Nodes (3): proxy.sh script, write_proxy_files(), write_proxy_installation()

### Community 15 - "CLI argument parsing"
Cohesion: 0.50
Nodes (3): parse_args(), args.sh script, usage()

### Community 16 - "Host integrations"
Cohesion: 0.60
Nodes (4): apply_host_integrations(), install_cron_tasks(), install_fail2ban_config(), system.sh script

## Knowledge Gaps
- **8 isolated node(s):** `SITE_ROOT`, `WAIT_ATTEMPTS`, `WAIT_SECONDS`, `VERSION`, `Redis Object Cache Option` (+3 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 123 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **8 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `services` connect `Compose network topology` to `Database service config`, `WordPress and Nginx services`, `Redis cache service`, `Traefik reverse proxy config`?**
  _High betweenness centrality (0.154) - this node is a cross-community bridge._
- **What connects `SITE_ROOT`, `WAIT_ATTEMPTS`, `WAIT_SECONDS` to the rest of the system?**
  _8 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Installer concepts and modes` be split into smaller, more focused modules?**
  _Cohesion score 0.07781649245063879 - nodes in this community are weakly interconnected._
- **Why does `wpcli` connect `Compose network topology` to `Site environment variables`, `Compose logging options`?**
  _High betweenness centrality (0.081) - this node is a cross-community bridge._
- **Should `Compose network topology` be split into smaller, more focused modules?**
  _Cohesion score 0.06666666666666667 - nodes in this community are weakly interconnected._
- **Why does `wordpress` connect `Compose network topology` to `Compose healthchecks`, `Site environment variables`, `Compose logging options`?**
  _High betweenness centrality (0.059) - this node is a cross-community bridge._
- **Should `Site environment variables` be split into smaller, more focused modules?**
  _Cohesion score 0.11255411255411256 - nodes in this community are weakly interconnected._