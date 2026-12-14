#!/usr/bin/env bash
set -euo pipefail

# Solo se ejecuta al inicializar un volumen nuevo de MariaDB.
: "${WP_DB_PASS:?Falta WP_DB_PASS}"
if [[ ${WP_DB_NAME:-} != novaharvest_blog || ${WP_DB_USER:-} != blog_app ]]; then
    echo 'La base y el usuario del diario deben ser novaharvest_blog y blog_app.' >&2
    exit 1
fi

# Duplica las comillas del valor antes de pasarlo a MariaDB.
pass_sql=${WP_DB_PASS//\'/\'\'}
MYSQL_PWD="$MARIADB_ROOT_PASSWORD" mariadb -u root <<SQL
SET SESSION sql_mode = 'NO_BACKSLASH_ESCAPES';
CREATE DATABASE IF NOT EXISTS \`${WP_DB_NAME}\`
    CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${WP_DB_USER}'@'%' IDENTIFIED BY '${pass_sql}';
GRANT ALL PRIVILEGES ON \`${WP_DB_NAME}\`.* TO '${WP_DB_USER}'@'%';
SQL
