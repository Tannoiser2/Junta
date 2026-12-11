#!/usr/bin/env python3
"""Scrive web/js/aree.js (nome e posizione di ogni area della mappa) leggendo scripts/dati.gd,
così la pagina dei telefoni può mostrare la porzione di mappa e far toccare l'area di arrivo."""
import json, os, re
q = os.path.join(os.path.dirname(__file__), '..')
s = open(os.path.join(q, 'scripts', 'dati.gd'), encoding='utf-8').read()
aree = {}
for m in re.finditer(r'"(\w+)": \{"n": "([^"]+)", "t": "(\w+)", "p": \[(\d+), (\d+)\]', s):
    aree[m.group(1)] = {'n': m.group(2), 't': m.group(3), 'x': int(m.group(4)), 'y': int(m.group(5))}
poli = json.load(open(os.path.join(q, 'assets', 'aree_poligoni.json')))
for k in aree:
    aree[k]['poly'] = poli.get(k, [])
open(os.path.join(q, 'web', 'js', 'aree.js'), 'w', encoding='utf-8').write(
    '// generato da tools/aree_js.py: posizioni sulla mappa intera (3861 x 2599)\nwindow.AREE = ' + json.dumps(aree, ensure_ascii=False) + ';\n')
print(len(aree), 'aree')
