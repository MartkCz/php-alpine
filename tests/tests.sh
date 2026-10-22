#!/usr/bin/env sh

set -e

DIRNAME=$(cd "$(dirname "$0")" && pwd)

if [ -z "$1" ]; then
    echo "Usage: $0 <image>"
    exit 1
fi

IMAGE="$1"

# A startup warning usually means that an extension cannot load a shared library
STARTUP_OUTPUT=$(docker run --rm "$IMAGE" php -r '' 2>&1)

if [ -n "$STARTUP_OUTPUT" ]; then
    echo "PHP does not start silently:"
    echo "$STARTUP_OUTPUT"
    exit 1
fi

docker run --rm -v "$DIRNAME:/mnt" -w /mnt "$IMAGE" php libraries.php
docker run --rm -v "$DIRNAME:/mnt" -w /mnt "$IMAGE" sh -c 'setup-production && php production.php'
docker run --rm "$IMAGE" composer --version
docker run --rm "$IMAGE" task --version
