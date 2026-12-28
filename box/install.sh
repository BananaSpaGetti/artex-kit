#!/bin/sh
set -eu
cd /opt/artex
exec 9>.install.lock
flock -n 9 || { echo "#0 [already building in the background, waiting]"; flock 9; }
[ ! -f .installed ] || exit 0
if [ ! -f .unpacked ]; then
  want=$(awk '/artex-v0.7.2-src.zip/{print $1}' /src/SHA256SUMS)
  have=$(sha256sum /src/artex-v0.7.2-src.zip | awk '{print $1}')
  [ -n "$want" ] && [ "$want" = "$have" ] || { echo "source zip does not match SHA256SUMS"; exit 1; }
  rm -rf .unpack
  mkdir .unpack
  unzip -q /src/artex-v0.7.2-src.zip -d .unpack
  tar -C .unpack/ARTEX-0.7.2 -cf - . | tar -xf - -C .
  rm -rf .unpack
  touch .unpacked
fi
sh /box/setup.sh
docker compose --progress plain --profile build-only build
docker compose up -d --no-build
touch .installed
