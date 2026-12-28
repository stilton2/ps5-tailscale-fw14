#!/usr/bin/env bash
# Compila tailscale.elf para la PS5 dentro de un contenedor (no instala nada en el portátil).
# Uso:  ./build.sh [arreglado|sdk1442|original]   (por defecto: arreglado)
# Resultado: ~/.cache/ps5-tailscale/out/<variante>/tailscale.elf
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
W=${PS5TS_WORK:-$HOME/.cache/ps5-tailscale}
mkdir -p "$W"
[ -d "$W/src" ]     || git clone -q https://github.com/holdmysocks/ps5-tailscale "$W/src"
[ -d "$W/sdk-src" ] || git clone -q https://github.com/ps5-payload-dev/sdk "$W/sdk-src"
git -C "$W/src" fetch -q --tags || true
git -C "$W/sdk-src" fetch -q || true
podman image exists ps5-tailscale-build || podman build -t ps5-tailscale-build -f "$AQUI/Containerfile" "$AQUI"
podman run --rm --userns=keep-id -v "$W:/w:Z" -v "$AQUI/patches:/patches:ro,Z" -v "$AQUI/build-inside.sh:/build-inside.sh:ro,Z" \
  -e TAG -e SDK_COMMIT -e VERSION ps5-tailscale-build bash /build-inside.sh "${1:-arreglado}"
