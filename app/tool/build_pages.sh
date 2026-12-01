#!/usr/bin/env bash
# Web antigua (saas-pulpo.pages.dev): publica Pultec en la raíz, igual que app.pultec.io (tool/build_pultec.sh).
# Pulcón ya no se publica en ningún sitio; los enlaces viejos a /industrial/ llevan a la raíz.
set -euo pipefail
cd "$(dirname "$0")/.."

bash tool/build_pultec.sh

rm -rf build/pages
cp -r build/pultec build/pages
cp -r ../landing build/pages/landing
printf '/industrial /  301\n/industrial/* /:splat  301\n' > build/pages/_redirects
