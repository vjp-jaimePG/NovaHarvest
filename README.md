# NovaHarvest

Proyecto de Implantación de Aplicaciones Web de Jaime Pico. NovaHarvest permite consultar los excedentes de productores del Valle del Jerte y registrar solicitudes de aviso.

## Arranque

Desde un clon limpio de NovaHarvest, ejecuta en la raíz y en este orden:

~~~bash
cp .env.example .env
./scripts/generar-certificados.sh
docker compose up -d --build --wait
./scripts/instalar-wordpress.sh
~~~

1. Copia las variables locales de ejemplo.
2. Genera el certificado para los dos sitios y localhost.
3. Construye PHP y arranca los servicios; MariaDB carga el SQL y prepara el diario si el volumen está vacío.
4. Instala y configura el diario con WP-CLI. Se puede repetir sin duplicar el contenido.

Para abrirlo en el navegador de Debian, añade a /etc/hosts:

~~~text
127.0.0.1 novaharvest.test blog.novaharvest.test
~~~

- Web: https://novaharvest.test/
- Diario: https://blog.novaharvest.test/
- Panel: https://blog.novaharvest.test/wp-admin/
- Adminer (solo local): http://127.0.0.1:8081/

Las pruebas con curl pueden usar --resolve y --cacert nginx/certs/novaharvest.crt sin editar /etc/hosts.

Para consultar las entradas con WP-CLI: docker compose run --rm -T wpcli wp post list.
Para parar sin perder datos: docker compose down.
Solo para empezar de cero después de respaldar lo que necesites: docker compose --profile tools down -v elimina las bases de datos y los archivos del diario. Después, ejecuta los cuatro comandos desde un clon nuevo.

La huerta ya está en marcha.

## Arquitectura

```mermaid
flowchart TD
    navegador["Navegador"] -->|"HTTP 8080 / HTTPS 8443"| web["web · nginx · 80 y 443"]
    navegador -->|"HTTP 127.0.0.1:8081"| adminer["adminer · Adminer · 8080"]
    web -->|"FastCGI · 9000"| php["php · PHP-FPM"]
    php -->|"MariaDB · 3306"| db["db · MariaDB"]
    adminer -->|"MariaDB · 3306"| db
```

El navegador que pide `http://novaharvest.test/excedentes.php` recibe una redirección 301 a HTTPS. En la segunda petición, nginx envía el script a `php:9000`. PHP-FPM ejecuta el código y consulta los excedentes en `db:3306` mediante PDO. PHP genera la tabla HTML y nginx devuelve el resultado al navegador.

`web` y `php` montan `./web` en `/usr/share/nginx/html`. Así PHP-FPM encuentra el archivo en la ruta que le pasa nginx. `db` utiliza el volumen `dbdata` en `/var/lib/mysql` para conservar los datos.

## Configuración

| Archivo o carpeta | Servicio | Destino o uso | Función |
|---|---|---|---|
| `compose.yaml` | Docker Compose | Se lee en el equipo anfitrión | Define servicios, puertos, dependencias y volúmenes. |
| `.env.example` | Docker Compose | Plantilla para crear `.env` en la raíz | Contiene ejemplos funcionales para la web y el diario. No guardar claves reales aquí. |
| `nginx/certs/` | `web` | `/etc/nginx/certs` | Contiene el certificado y la clave que se generan en cada equipo. |
| `php/Dockerfile` | `php` | Contexto de construcción `./php` | Parte de `php:8.3-fpm-alpine` e instala `pdo_mysql` y `mysqli`. |
| `php/www.conf` | `php` | `/usr/local/etc/php-fpm.d/www.conf` | Configura el puerto 9000 y los procesos de PHP-FPM. |
| `php/php.ini` | `php` | `/usr/local/etc/php/conf.d/novaharvest.ini` | Configura la memoria, los errores y la zona horaria. |
| nginx/conf.d/00-http.conf | web | /etc/nginx/conf.d/00-http.conf | Redirige HTTP a HTTPS. |
| nginx/conf.d/novaharvest.conf | web | /etc/nginx/conf.d/novaharvest.conf | Sirve la web principal y envía PHP al servicio php. |
| nginx/conf.d/blog.conf | web | /etc/nginx/conf.d/blog.conf | Sirve el diario y pasa PHP a wordpress. |
| db/init/01-novaharvest.sql | db | /docker-entrypoint-initdb.d/01-novaharvest.sql | Crea las tablas, productos iniciales y permisos de la web. |
| db/init/02-blog.sh | db | /docker-entrypoint-initdb.d/02-blog.sh | Crea la base y el usuario del diario. |
| wordpress/uploads.ini | wordpress | /usr/local/etc/php/conf.d/uploads.ini | Configura los límites de subida y edición. |
| scripts/generar-certificados.sh | Equipo anfitrión | nginx/certs/ | Crea el certificado local autofirmado. |
| scripts/instalar-wordpress.sh | Equipo anfitrión y wpcli | /var/www/html | Instala y configura WordPress desde la terminal. |
| `.gitignore` | Git | Se lee en el equipo anfitrión | Excluye `.env` y los certificados del repositorio. |

## Base de datos

La base `novaharvest` tiene dos tablas:

- `excedentes`: contiene el producto, el productor, el pueblo, los kilos y el precio por kilo. El SQL carga cinco productos y la web muestra los cuatro que tienen más de cero kilos.
- `avisos`: guarda el nombre, el correo, el producto solicitado y la fecha del aviso. MariaDB asigna la fecha al insertar el registro.

La aplicación utiliza `novaharvest_app`. Tiene `SELECT` para consultar datos e `INSERT` para registrar avisos sobre `novaharvest.*`. La contraseña de `root` se utiliza para tareas de administración.

Para comprobar los permisos:

```bash
docker compose exec db mariadb -u root -p
```

```sql
SHOW GRANTS FOR 'novaharvest_app'@'%';
EXIT;
```

La salida debe incluir `USAGE` y `SELECT, INSERT` sobre `novaharvest.*`.

## Configuración del diario

| Ajuste | Valor | Dónde se configura |
|---|---|---|
| Conexión del diario | db, novaharvest_blog y blog_app | wp-config.php desde Compose |
| Prefijo de tablas | nh_ | wp-config.php desde Compose |
| Revisiones y papelera | 5 revisiones y 12 días | wp-config.php desde Compose |
| Tamaño de archivo y petición | 25 MB por archivo y 30 MB por petición | uploads.ini |
| Memoria, tiempo y variables | 256 MB, 120 s y 1700 | uploads.ini |
| Tamaño máximo del cuerpo del diario | 30 MB | nginx/conf.d/blog.conf |
| Cabecera del diario | X-Cosecha: jerte | nginx/conf.d/blog.conf |
| Idioma y zona horaria | es_ES y Europe/Madrid | Base de datos vía WP-CLI |
| Fecha y hora | j \d\e F \d\e Y y H:i | Base de datos vía WP-CLI |
| Inicio de semana | Lunes | Base de datos vía WP-CLI |
| Título y descripción | WP_TITLE; Excedentes del Valle del Jerte, sin desperdicio | Base de datos vía WP-CLI |
| Enlaces permanentes | /%postname%/ | Base de datos vía WP-CLI y resolución en Nginx |
| Indexación y registro | Desactivados | Base de datos vía WP-CLI |
| Comentarios y pingbacks | Aprobación manual y avisos desactivados en ambos sentidos | Base de datos vía WP-CLI |
| Entradas por página | 7 | Base de datos vía WP-CLI |
| Tema | Twenty Twenty-Five; los demás se eliminan | WP-CLI |
| Plugins de ejemplo | Akismet y Hello Dolly se eliminan | WP-CLI |
