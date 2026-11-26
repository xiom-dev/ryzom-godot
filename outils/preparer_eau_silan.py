#!/usr/bin/env python3
"""Extract the native water textures of Silan from the client archives.

Reads the nine .dds used by the two CWaterShape (lake and pond) in every
client .bnp, writes them as PNG in modeles/silan/eau/ (lowercase names) and
describes them in donnees/silan/eau.json (archive, entry, bytes, sha256 of
the .dds, dimensions). The client is only read, never modified.
"""

import hashlib
import io
import json
from pathlib import Path
import sys

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
CLIENT = Path.home() / '.local/share/Ryzom/ryzom_live/data'
SORTIE = ROOT / 'modeles/silan/eau'
MANIFESTE = ROOT / 'donnees/silan/eau.json'

sys.path.insert(0, str(ROOT / 'outils' / 'silan'))
from nel import BNP  # existing BNP reader, unmodified

# groupe "lac" (water_lac_tryker_newbieland) ou "mare" (ju_water_jungle2_coude)
TEXTURES = [
    ('waterenvmap.dds', 'lac'),
    ('water_night_envmap.dds', 'lac'),
    ('waterunderenvmap.dds', 'lac'),
    ('waterbump.dds', 'lac'),
    ('waterdisplace.dds', 'commun'),
    ('ju_mares_envmap_day.dds', 'mare'),
    ('ju_mares_envmap_night.dds', 'mare'),
    ('watermaraisunderenvmap.dds', 'mare'),
    ('ju_mares_bump.dds', 'mare'),
]


def index_dds():
    """lowercase .dds name -> (archive file name, archive path)"""
    index = {}
    for p in sorted(CLIENT.glob('*.bnp')):
        for nom in BNP(p).entries:
            if nom.endswith('.dds') and nom not in index:
                index[nom] = (p.name, p)
    return index


def main():
    SORTIE.mkdir(parents=True, exist_ok=True)
    index = index_dds()
    entrees = []
    for nom, groupe in TEXTURES:
        trouve = index.get(nom)
        if trouve is None:
            raise SystemExit('introuvable dans les .bnp du client : ' + nom)
        archive, chemin = trouve
        donnees = BNP(chemin).read(nom)
        empreinte = hashlib.sha256(donnees).hexdigest()
        with Image.open(io.BytesIO(donnees)) as im:
            largeur, hauteur = im.size
            png = SORTIE / (Path(nom).stem + '.png')
            im.convert('RGBA').save(png)
        entrees.append({
            'nom': Path(nom).stem + '.png',
            'dds': nom,
            'archive': archive,
            'octets': len(donnees),
            'sha256_dds': empreinte,
            'largeur': largeur,
            'hauteur': hauteur,
            'groupe': groupe,
        })
        print('%s <- %s (%d octets, %dx%d)' % (nom, archive, len(donnees), largeur, hauteur))
    manifeste = {'version': 1, 'textures': entrees}
    MANIFESTE.write_text(json.dumps(manifeste, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    print('%d textures -> %s et %s' % (len(entrees), SORTIE, MANIFESTE))


if __name__ == '__main__':
    main()
