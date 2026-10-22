## PHP Alpine images

Docker Hub: https://hub.docker.com/r/martkcz/php-alpine

## Images

| Image | Contents |
| --- | --- |
| `martkcz/php-alpine:8.5` | PHP CLI, Composer |
| `martkcz/php-alpine:8.5-roadrunner` | PHP CLI, Composer, RoadRunner (`rr`) |

Extensions and their versions are listed in [versions.md](versions.md).

## Usage

- Images start in development mode: `php.ini-development` and Xdebug loaded with `xdebug.mode=off`.
  `xphp` runs PHP with `xdebug.mode=debug`.
- `RUN setup-production` switches to `php.ini-production` and removes Xdebug.
- OPcache is enabled for CLI with `opcache.validate_timestamps = 0`; development setups enable the timestamps in their own ini.
- Custom settings go to `$PHP_CUSTOM_INI` (`conf.d/99_custom.ini`), loaded after the extensions (`00_*.ini`) and the image defaults (`10_*.ini`).
- The entrypoint runs every `/startup/*.sh` script before the command.
- The image runs as root, so the projects can still `apk add` their own packages; switch to their own `USER` afterwards.

Environment variables: `PHP_INI_DIR`, `PHP_CUSTOM_INI_DIR`, `PHP_CUSTOM_INI`, `BUILD_HOME` (`/app`), `BUILD_STARTUP` (`/startup`), `DOCKER_CONTAINER` (`1`).
`BUILD_PHP_CUSTOM_INI_DIR` and `BUILD_PHP_CUSTOM_INI` are deprecated aliases.

## Building

All images are built from one [Dockerfile](Dockerfile): the `build` stage compiles the extensions on the official `php:<version>-cli-alpine` image,
the `cli` stage copies PHP to a plain Alpine image and installs its shared libraries with apk, and the `roadrunner` stage adds `rr`.

```sh
task build         # build all images
task test          # test all images
task push          # push all images to Docker Hub
task release       # build, test and push all images, then update versions.md
task versions      # write extension versions to versions.md
task php-version   # print the PHP version of each image
task benchmark     # run the benchmark on each PHP version
```

Images are every combination of `PHP_VERSIONS` and `TARGETS` (Dockerfile targets) in [Taskfile.dist.yml](Taskfile.dist.yml);
a new PHP version or image variant is added there. `IMAGE` can be overridden to build and test under another name, e.g. `task build test IMAGE=php-alpine-local`.

Build arguments: `php_version`, `alpine_version`, `roadrunner_version` and `go_task_version`.
go-task is built from source without the S3 and GCS support of remote Taskfiles, which would link the AWS and Google Cloud SDKs.
