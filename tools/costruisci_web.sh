#!/bin/bash
# Esporta il tavolo (Godot web) in build/web e ci copia accanto la pagina dei telefoni con immagini e font.
# Uso: tools/costruisci_web.sh [comando godot]
set -e
cd "$(dirname "$0")/.."
GODOT=${1:-godot}
rm -rf build/web
mkdir -p build/web/img build/web/font
$GODOT --headless --path . --import >/dev/null 2>&1 || true
$GODOT --headless --path . --export-release "Web" build/web/index.html
test -f build/web/index.pck
python3 tools/aree_js.py
cp -r web/telefono.html web/js web/css build/web/
cp -r assets/img/* build/web/img/
cp assets/font/*.ttf build/web/font/
# numero di versione (data e ora) per non far usare al browser i file vecchi
V=$(date -u +%Y%m%d%H%M)
sed -i "s/__VERSIONE__/$V/g" build/web/index.html
sed -i "s#js/telefono.js#js/telefono.js?v=$V#; s#js/aree.js#js/aree.js?v=$V#; s#css/telefono.css#css/telefono.css?v=$V#" build/web/telefono.html
touch build/web/.nojekyll
echo "Pronto in build/web"
