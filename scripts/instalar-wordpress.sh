#!/usr/bin/env bash
set -euo pipefail

# Las variables del diario salen de la plantilla local de Compose.
if [[ ! -f .env ]]; then
    echo 'Copia .env.example a .env antes de instalar el diario.' >&2
    exit 1
fi
# shellcheck source=/dev/null
source ./.env
: "${WP_URL:?Falta WP_URL}" "${WP_TITLE:?Falta WP_TITLE}" \
  "${WP_ADMIN_USER:?Falta WP_ADMIN_USER}" "${WP_ADMIN_PASS:?Falta WP_ADMIN_PASS}" \
  "${WP_ADMIN_EMAIL:?Falta WP_ADMIN_EMAIL}" "${WP_REVISOR_PASS:?Falta WP_REVISOR_PASS}"
if [[ ${WP_ADMIN_USER,,} == admin ]]; then
    echo 'El administrador del diario no puede llamarse admin.' >&2
    exit 1
fi

# WP-CLI comparte los archivos con WordPress y no queda arrancada.
wp() {
    docker compose run --rm -T wpcli wp --path=/var/www/html "$@"
}

# Instala el núcleo solo si aún no está instalado.
nueva=0
if ! wp core is-installed; then
    wp core install --url="$WP_URL" --title="$WP_TITLE" \
        --admin_user="$WP_ADMIN_USER" --admin_password="$WP_ADMIN_PASS" \
        --admin_email="$WP_ADMIN_EMAIL" --skip-email
    nueva=1
fi

# Estos ajustes se vuelven a aplicar en cada ejecución.
if ! wp language core is-installed es_ES; then
    wp language core install es_ES
fi
wp site switch-language es_ES
wp option update timezone_string Europe/Madrid
wp option update date_format 'j \d\e F \d\e Y'
wp option update time_format 'H:i'
wp option update start_of_week 1
wp option update blogname "$WP_TITLE"
wp option update blogdescription 'Excedentes del Valle del Jerte, sin desperdicio'
wp rewrite structure '/%postname%/'
wp option update blog_public 0
wp option update comment_moderation 1
wp option update default_pingback_flag 0
wp option update default_ping_status closed
wp option update users_can_register 0
wp option update posts_per_page 7

# Conserva Twenty Twenty-Five y elimina los dos plugins de ejemplo.
if ! wp theme is-installed twentytwentyfive; then
    wp theme install twentytwentyfive
fi
wp theme activate twentytwentyfive
temas="$(wp theme list --field=name)"
while IFS= read -r tema; do
    if [[ -n "$tema" && "$tema" != twentytwentyfive ]]; then
        wp theme delete "$tema"
    fi
done <<< "$temas"
for plugin in akismet hello; do
    if wp plugin is-installed "$plugin"; then
        wp plugin delete "$plugin"
    fi
done

# Las categorías y entradas se crean una sola vez.
publica() {
    wp post create --post_type=post --post_status=publish --post_name="$1" \
        --post_title="$2" --post_category="$3" --post_content="$4"
}
if (( nueva )); then
    for muestra in 'post hello-world' 'page sample-page'; do
        read -r tipo slug <<< "$muestra"
        demo="$(wp post list --post_type="$tipo" --name="$slug" --format=ids)"
        if [[ -n "$demo" ]]; then wp post delete "$demo" --force; fi
    done
    noticias="$(wp term create category Noticias --slug=noticias --porcelain)"
    recetas="$(wp term create category Recetas --slug=recetas --porcelain)"
    productores="$(wp term create category Productores --slug=productores --porcelain)"
    wp term create category Trueques --slug=trueques
    wp post create --post_type=page --post_status=publish --post_title='Quiénes somos' \
        --post_name=quienes-somos --post_content='Somos una cooperativa del Valle del Jerte. Acercamos los excedentes de las huertas a los vecinos. En el diario compartimos noticias, recetas e historias de los productores.'
    publica arranca-la-campana-de-la-cereza 'Arranca la campaña de la cereza' "$noticias" \
        'Empieza la recogida de cerezas en las primeras fincas del valle. Publicaremos en la web los lotes que queden disponibles cada semana.'
    publica mermelada-de-cereza 'Mermelada de cereza para aprovechar la fruta madura' "$recetas" \
        'Deshuesa las cerezas maduras y cuécelas a fuego suave con azúcar y un poco de zumo de limón. Remueve hasta que espese y déjala enfriar.'
    publica huerta-los-castanos 'Huerta Los Castaños: tres generaciones en Cabezuela' "$productores" \
        'En Cabezuela trabajan juntos abuelos, hijos y nietos en la Huerta Los Castaños. Los lotes que no salen al mercado se ofrecen a través de la cooperativa.'
    wp user create revisor_valle revisor@novaharvest.test --role=contributor --user_pass="$WP_REVISOR_PASS"
fi

echo 'El diario de NovaHarvest está configurado.'
