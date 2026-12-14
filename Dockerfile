# syntax=docker/dockerfile:1

ARG php_version=8.5
ARG alpine_version=3.24
# bulios/stocks answers a request with Worker::stop() and relies on RoadRunner handing it to another worker
# (lib/Runtime/RoadRunnerRuntimeRunner.php), verified on 2025.1.15: check it again before raising this version.
ARG roadrunner_version=3.4.0
ARG go_task_version=3.55.0

FROM ghcr.io/roadrunner-server/roadrunner:${roadrunner_version} AS roadrunner-binary

# go-task without the S3 and GCS getters of go-getter (used for remote Taskfiles), which link the AWS and Google Cloud SDKs
# and make the binary almost three times larger
FROM golang:1.26-alpine AS go-task-binary

ARG go_task_version

RUN set -eux; \
    mkdir /src; \
    cd /src; \
    wget -qO- "https://github.com/go-task/task/archive/refs/tags/v${go_task_version}.tar.gz" | tar -xz --strip-components=1; \
    go mod download github.com/hashicorp/go-getter; \
    cp -r "$(go list -m -f '{{.Dir}}' github.com/hashicorp/go-getter)" /go-getter; \
    chmod -R u+w /go-getter; \
    rm /go-getter/get_s3.go /go-getter/get_gcs.go; \
    sed -i -e '/"gcs": *new(GCSGetter),/d' -e '/"s3": *new(S3Getter),/d' /go-getter/get.go; \
    go mod edit -replace github.com/hashicorp/go-getter=/go-getter; \
    CGO_ENABLED=0 go build -trimpath -ldflags '-s -w' -o /usr/local/bin/task ./cmd/task; \
    if go version -m /usr/local/bin/task | grep -E 'aws-sdk-go|cloud.google.com'; then \
        echo 'go-task still links the AWS or Google Cloud SDK'; \
        exit 1; \
    fi

# Compiles the extensions on top of the official image; the final image takes only PHP from /usr/local
FROM php:${php_version}-cli-alpine${alpine_version} AS build

# Core: bcmath, exif, gd, gmp, intl, pcntl, pdo_mysql, sockets, zip (opcache is built into PHP since 8.5)
# Third-party: brotli, ds, igbinary, imagick, redis, xdebug, from their GitHub tags (pecl.php.net is unreliable)
# - ds stays on 1.6.0: ds 2.0 removed Ds\Hashable
# - redis is built with the igbinary serializer and the zstd and lz4 compressions, so igbinary is installed first
RUN set -eux; \
    apk add --no-cache --virtual .build-deps $PHPIZE_DEPS linux-headers \
        freetype-dev gmp-dev icu-dev libavif-dev libjpeg-turbo-dev libpng-dev libwebp-dev libzip-dev \
        brotli-dev imagemagick-dev lz4-dev zstd-dev; \
    docker-php-source extract; \
    download_extension() { \
        curl -fsSL --retry 3 -o /tmp/extension.tar.gz "https://github.com/$2/archive/refs/tags/$3.tar.gz"; \
        mkdir "/usr/src/php/ext/$1"; \
        tar -xzf /tmp/extension.tar.gz --strip-components=1 -C "/usr/src/php/ext/$1"; \
        rm /tmp/extension.tar.gz; \
    }; \
    download_extension brotli kjdev/php-ext-brotli 0.21.0; \
    download_extension ds php-ds/ext-ds v1.6.0; \
    download_extension igbinary igbinary/igbinary 3.2.17RC1; \
    download_extension imagick Imagick/imagick 3.8.1; \
    sed -i 's/@PACKAGE_VERSION@/3.8.1/' /usr/src/php/ext/imagick/php_imagick.h; \
    download_extension redis phpredis/phpredis 6.3.0; \
    download_extension xdebug xdebug/xdebug 3.5.3; \
    docker-php-ext-install -j"$(nproc)" igbinary; \
    docker-php-ext-configure brotli --with-libbrotli; \
    docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp --with-avif; \
    docker-php-ext-configure redis --enable-redis-igbinary --enable-redis-zstd --with-libzstd --enable-redis-lz4 --with-liblz4; \
    docker-php-ext-install -j"$(nproc)" bcmath brotli ds exif gd gmp imagick intl pcntl pdo_mysql redis sockets xdebug zip; \
    docker-php-source delete; \
    apk del --no-network .build-deps

COPY source/10_xdebug.ini "$PHP_INI_DIR/conf.d/"

# docker-php-ext-<name>.ini -> 00_<name>.ini, so the extensions load before the 10_* and 99_custom.ini settings
RUN set -eux; \
    for file in "$PHP_INI_DIR"/conf.d/docker-php-ext-*.ini; do \
        name="$(basename "$file" .ini)"; \
        mv "$file" "$PHP_INI_DIR/conf.d/00_${name#docker-php-ext-}.ini"; \
    done; \
    cp "$PHP_INI_DIR/php.ini-development" "$PHP_INI_DIR/php.ini"

# Shared libraries needed by PHP and its extensions, as apk "so:" dependencies for the final image
RUN scanelf --needed --nobanner --format '%n#p' --recursive /usr/local/bin/php /usr/local/lib/php/extensions \
        | tr ',' '\n' \
        | sort -u \
        | awk 'system("[ -e /usr/local/lib/" $1 " ]") == 0 { next } { print "so:" $1 }' \
        > /php-runtime-deps

FROM alpine:${alpine_version} AS cli

LABEL org.opencontainers.image.source="https://github.com/MartkCz/php-alpine"

ENV PHP_INI_DIR="/usr/local/etc/php"
ENV PHP_CUSTOM_INI_DIR="/usr/local/etc/php/conf.d"
ENV PHP_CUSTOM_INI="/usr/local/etc/php/conf.d/99_custom.ini"
# Deprecated, use PHP_CUSTOM_INI_DIR and PHP_CUSTOM_INI
ENV BUILD_PHP_CUSTOM_INI_DIR="/usr/local/etc/php/conf.d"
ENV BUILD_PHP_CUSTOM_INI="/usr/local/etc/php/conf.d/99_custom.ini"
ENV BUILD_HOME="/app"
ENV BUILD_STARTUP="/startup"
ENV DOCKER_CONTAINER="1"

# apk upgrade: the packages of the Alpine image itself (libssl3, busybox) get fixes between its point releases
# icu-data-full: all ICU locales and transliterators (Alpine ships only English by default)
# imagemagick: Imagick coders and configuration
# patch: tool for the projects built on the image
RUN --mount=type=bind,from=build,source=/php-runtime-deps,target=/tmp/php-runtime-deps \
    set -eux; \
    apk upgrade --no-cache; \
    apk add --no-cache --virtual .php-rundeps $(cat /tmp/php-runtime-deps); \
    apk add --no-cache icu-data-full imagemagick patch; \
    mkdir /startup

COPY --from=build /usr/local/bin/php /usr/local/bin/php
COPY --from=build /usr/local/lib/php /usr/local/lib/php
COPY --from=build /usr/local/etc/php /usr/local/etc/php
COPY --from=composer/composer:2-bin /composer /usr/bin/composer
COPY --from=go-task-binary /usr/local/bin/task /usr/local/bin/task

COPY source/bin/ /usr/local/bin/
COPY source/10_enable-opcache.ini "$PHP_CUSTOM_INI_DIR/"
COPY --chmod=0755 source/entrypoint.sh /

WORKDIR /app

STOPSIGNAL SIGTERM

ENTRYPOINT ["/entrypoint.sh"]

CMD ["php"]

FROM cli AS roadrunner

COPY --from=roadrunner-binary /usr/bin/rr /usr/local/bin/rr
