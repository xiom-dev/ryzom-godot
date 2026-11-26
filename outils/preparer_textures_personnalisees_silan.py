#!/usr/bin/env python3
"""Prepare les textures HD/creatives actives dans le client local pour Godot.

Sans argument : inventaire. --convertir : copie les images utilisees par le
decor dans un profil separe ; ne modifie ni les originaux ni le client Ryzom.
Les archives PadUI servent d'index ; aucun paquet complet n'est decompresse.
"""
import argparse
import hashlib
import json
from pathlib import Path
import unicodedata

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
USER = Path.home()/'.local/share/Ryzom/0/user'
PAQUETS = Path.home()/'jeu/ryzom/xiom-dev/site-domaine/padui/textures'


def cle(nom):
    return unicodedata.normalize('NFC', Path(nom).stem).casefold()


def sha256(chemin):
    return hashlib.sha256(chemin.read_bytes()).hexdigest()


def preparer(root=ROOT, user=USER, paquets=PAQUETS, convertir=False):
    root, user, paquets = Path(root), Path(user), Path(paquets)
    index_path = paquets/'textures.json'
    index = json.loads(index_path.read_text())
    lots = {}
    for famille in ('hd', 'creatif'):
        for lot in index['jeux'].get(famille, []):
            for nom in lot['noms']:
                lots.setdefault(cle(nom), []).append({'famille': famille, 'paquet': lot['nom']})
    actifs_path = user/'padui_textures.json'
    actifs = json.loads(actifs_path.read_text()) if actifs_path.exists() else {}
    candidats = {}
    for fichier in user.rglob('*'):
        if fichier.is_file() and fichier.suffix.lower() in ('.dds', '.tga', '.png'):
            candidats.setdefault(cle(fichier.name), []).append(fichier)
    manifeste = {'version': 1, 'description': 'Textures HD et creatives du decor ; terrain et lightmaps exclus',
                 'source_utilisateur': str(user), 'index_paquets': str(index_path),
                 'sha256_index': sha256(index_path), 'version_index': index.get('version'),
                 'jeu_actif_client': actifs.get('jeu'), 'textures': {}, 'sans_remplacement': [], 'ambigues': []}
    images = []
    priorites = {'.dds': 0, '.tga': 1, '.png': 2}
    for originale in sorted((root/'modeles/silan/textures').glob('*.png')):
        nom = cle(originale.name)
        choix = sorted(candidats.get(nom, []), key=lambda p: (priorites[p.suffix.lower()], str(p)))
        if nom not in lots or not choix:
            manifeste['sans_remplacement'].append(originale.name)
            continue
        source = choix[0]
        memes_priorites = [p for p in choix if priorites[p.suffix.lower()] == priorites[source.suffix.lower()]]
        empreinte = sha256(source)
        if any(sha256(p) != empreinte for p in memes_priorites):
            manifeste['ambigues'].append({'texture': originale.name, 'candidats': [str(p) for p in memes_priorites]})
            manifeste['sans_remplacement'].append(originale.name)
            continue
        with Image.open(source) as image:
            rgba = image.convert('RGBA')
            rgba.load()
        with Image.open(originale) as ancienne:
            taille_originale = list(ancienne.size)
        cible = root/'modeles/silan/textures_personnalisees'/originale.name
        chemin_original = 'res://' + originale.relative_to(root).as_posix()
        entree = {'personnalisee': 'res://' + cible.relative_to(root).as_posix(),
                  'source': str(source), 'sha256_source': empreinte,
                  'taille_originale': taille_originale, 'taille_personnalisee': list(rgba.size),
                  'paquets_candidats': lots[nom]}
        manifeste['textures'][chemin_original] = entree
        images.append((cible, rgba, entree))
    if convertir:
        # Valider/decoder tout le lot avant de modifier le profil prepare.
        for cible, rgba, entree in images:
            cible.parent.mkdir(parents=True, exist_ok=True)
            if cible.exists():
                with Image.open(cible) as precedente:
                    identique = precedente.size == rgba.size and precedente.convert('RGBA').tobytes() == rgba.tobytes()
            else:
                identique = False
            if not identique:
                rgba.save(cible)
            entree['sha256_png'] = sha256(cible)
        destination = root/'donnees/silan/textures_personnalisees.json'
        destination.parent.mkdir(parents=True, exist_ok=True)
        contenu = json.dumps(manifeste, ensure_ascii=False, indent=2) + '\n'
        if not destination.exists() or destination.read_text() != contenu:
            destination.write_text(contenu)
    return manifeste


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--convertir', action='store_true')
    args = parser.parse_args()
    resultat = preparer(convertir=args.convertir)
    print('%d textures HD/creatives disponibles ; %d textures natives conservees' % (
        len(resultat['textures']), len(resultat['sans_remplacement'])))
    print('Profil actif du client Ryzom :', resultat['jeu_actif_client'])
    for ambiguite in resultat['ambigues']:
        print('Conservee d origine, plusieurs fichiers differents :', ambiguite['texture'])
    if args.convertir:
        print('Profil ecrit dans modeles/silan/textures_personnalisees/ et donnees/silan/textures_personnalisees.json')
    else:
        print('Lecture seule ; ajouter --convertir pour preparer les PNG.')


if __name__ == '__main__':
    main()
