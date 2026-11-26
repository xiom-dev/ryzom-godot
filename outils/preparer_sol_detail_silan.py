#!/usr/bin/env python3
"""Prepare les diffuses detaillees du sol sans reconstruire son maillage.

Les diffuses natives et PadUI sont conservees a leur resolution complete.
Des tables lues sur le CPU servent a fabriquer les textures des patches
proches, affiches avec des materiaux Godot classiques. Les rotations et les
deux couches de transition NeL sont conservees, y compris dans le sol lointain.
Les lumels restent une etape distincte.
Sans --convertir, ne produit aucun fichier.
"""
import argparse
import io
import json
import math
from pathlib import Path
import sys

import numpy as np
from PIL import Image

from preparer_textures_personnalisees_silan import cle, sha256, USER, PAQUETS, ROOT
sys.path.insert(0, str(Path(__file__).parent/'silan'))
from nel import BNP, read_bank, read_zone
from textures_terrain import TerrainTextures, nom_image, entree_printemps, quart_tuile

CLIENT = Path.home()/'.local/share/Ryzom/ryzom_live/data'
TAILLE = 256
CASE = 18  # 16 tuiles maximum par patch, plus une marge de chaque cote.


def source_personnalisee(nom, candidats, lots):
    """Refuse les conflits de casse/contenu et les textures evenementielles."""
    identifiant = cle(nom)
    if identifiant not in lots:
        return None, []
    fichiers = sorted(candidats.get(identifiant, []), key=str)
    if not fichiers:
        return None, []
    empreinte = sha256(fichiers[0])
    if any(sha256(p) != empreinte for p in fichiers[1:]):
        return None, [str(p) for p in fichiers]
    return fichiers[0], []


def table_zone(patches, bank, numeros, couche=0, masques=None):
    """Base : R=numero+1, G=quart ou 4, B=ordres S/T, A=rotation.

    Transition : R=numero+1, G=masque+1, B=rotation diffuse, A=rotation alpha.

    Chaque table suit le rangement des patches de TerrainTextures.zone().
    Le remplissage des cases vides par la derniere tuile permet de borner
    l'echantillonnage aux bords des petits patches sans changer leurs UV.
    """
    colonnes = math.ceil(math.sqrt(len(patches)))
    largeur = colonnes*CASE
    table = np.zeros((largeur, largeur, 4), dtype=np.uint8)
    for i, patch in enumerate(patches):
        s, t = patch['s'], patch['t']
        if not (1 <= s <= 16 and 1 <= t <= 16):
            raise ValueError('Ordres de patch hors limites')
        lignes = patch['tiles'].reshape(t, s, 4)
        bloc = np.zeros((t, s, 4), dtype=np.uint8)
        for y in range(t):
            for x in range(s):
                flags = int(lignes[y, x, 0])
                idx = int(lignes[y, x, couche+1])
                if idx == 65535:
                    continue
                nom = nom_image(bank[idx]['diffuse'])
                numero = numeros[nom]
                if not 0 <= numero < 255:
                    raise ValueError('La table RGBA8 accepte au maximum 255 diffuses')
                rotation = (flags >> (couche*2)) & 3
                if couche == 0:
                    bloc[y, x] = (numero+1, quart_tuile(nom, flags), (s-1)+16*(t-1), rotation)
                else:
                    masque = masques[nom_image(bank[idx]['alpha'])]
                    bloc[y, x] = (numero+1, masque+1, rotation, (rotation+(bank[idx]['flags']&15))&3)
        bloc = np.pad(bloc, ((1, 17-t), (1, 17-s), (0, 0)), mode='edge')
        x, y = (i % colonnes)*CASE, (i // colonnes)*CASE
        table[y:y+CASE, x:x+CASE] = bloc
    return Image.fromarray(table)


def sauver_image(cible, image):
    cible.parent.mkdir(parents=True, exist_ok=True)
    if cible.exists():
        with Image.open(cible) as precedente:
            if precedente.mode == image.mode and precedente.size == image.size and precedente.tobytes() == image.tobytes():
                return
    temporaire = cible.with_suffix('.tmp')
    image.save(temporaire, format='PNG')
    temporaire.replace(cible)


def verifier_uv(root, gltf, zones):
    """Refuse une table qui ne correspond pas au terrain actuellement importe."""
    if len(gltf['meshes']) != len(zones):
        raise ValueError('Le nombre de zones differe du terrain glTF')
    binaire = (root/'modeles/silan'/gltf['buffers'][0]['uri']).read_bytes()
    for mesh, (nom, patches) in zip(gltf['meshes'], zones):
        if mesh['name'] != nom:
            raise ValueError('Ordre des zones different du terrain glTF : '+nom)
        primitive = mesh['primitives'][0]
        acc = gltf['accessors'][primitive['attributes']['TEXCOORD_0']]
        vue = gltf['bufferViews'][acc['bufferView']]
        if acc['componentType'] != 5126 or acc['type'] != 'VEC2' or vue.get('byteStride', 8) != 8:
            raise ValueError('UV du terrain non pris en charge')
        uv = np.frombuffer(binaire, dtype='<f4', count=acc['count']*2,
                           offset=vue.get('byteOffset', 0)+acc.get('byteOffset', 0)).reshape(-1, 2)
        raccords = mesh.get('extras',{}).get('raccords_silan')
        n = raccords['divisions'] if raccords else math.isqrt(len(uv)//len(patches))-1
        grille = len(patches)*(n+1)**2
        if n < 1 or len(uv) < grille or (not raccords and len(uv) != grille):
            raise ValueError('Grille UV non reconnue : '+nom)
        colonnes = math.ceil(math.sqrt(len(patches)))
        taille = 2**math.ceil(math.log2(colonnes*130))
        for i, patch in enumerate(patches):
            x, y = (i % colonnes)*130+1, (i // colonnes)*130+1
            us, vs = np.meshgrid(np.linspace(x, x+patch['s']*8, n+1)/taille,
                                 np.linspace(y, y+patch['t']*8, n+1)/taille)
            attendu = np.stack([us, vs], axis=-1).reshape(-1, 2)
            if not np.allclose(uv[i*(n+1)**2:(i+1)*(n+1)**2], attendu, atol=1e-7, rtol=0):
                raise ValueError('UV atlas incompatibles : '+nom)
        if raccords:
            from raccords_terrain import indices_bord
            if raccords['sommets_grille'] != grille or not np.all(np.isfinite(uv)) or np.any((uv<0)|(uv>1)):
                raise ValueError('UV du terrain raccorde incoherents : '+nom)
            for patch,bord,sommets in raccords['bords_subdivises']:
                indices = indices_bord(patch,bord,n)
                t = np.linspace(0,1,len(sommets))[:,None]
                attendu = uv[indices[0]]*(1-t)+uv[indices[-1]]*t
                if not np.allclose(uv[sommets],attendu,atol=1e-7,rtol=0):
                    raise ValueError('UV du bord subdivise incompatibles : '+nom)


def preparer(root=ROOT, client=CLIENT, user=USER, paquets=PAQUETS, convertir=False):
    root, client, user, paquets = map(Path, (root, client, user, paquets))
    terrain = root/'modeles/silan/terrain.gltf'
    gltf = json.loads(terrain.read_text())
    _, bank = read_bank(BNP(client/'jungle_bank.bnp').read('jungle.smallbank'))
    archive = BNP(client/'newbieland_zones.bnp')
    zones = [(nom, read_zone(archive.read(nom))['patches']) for nom in archive.entries]
    verifier_uv(root, gltf, zones)
    utilises = {int(idx) for _, patches in zones for p in patches
                for idx in p['tiles'][:, 1:].flat if idx != 65535}
    transitions = {int(idx) for _, patches in zones for p in patches
                   for idx in p['tiles'][:, 2:].flat if idx != 65535}
    noms = sorted({nom_image(bank[idx]['diffuse']) for idx in utilises})
    noms_masques = sorted({nom_image(bank[idx]['alpha']) for idx in transitions})
    if len(noms) > 255 or len(noms_masques) > 255:
        raise ValueError('Trop de diffuses pour la table RGBA8')
    numeros = {nom: i for i, nom in enumerate(noms)}
    numeros_masques = {nom: i for i, nom in enumerate(noms_masques)}
    index_path = paquets/'textures.json'
    index = json.loads(index_path.read_text())
    lots = {}
    for famille in ('hd', 'creatif'):
        for lot in index['jeux'].get(famille, []):
            for nom in lot['noms']:
                lots.setdefault(cle(nom), []).append({'famille': famille, 'paquet': lot['nom']})
    candidats = {}
    for fichier in user.rglob('*'):
        if fichier.is_file() and fichier.suffix.lower() == '.dds':
            candidats.setdefault(cle(fichier.name), []).append(fichier)
    actifs_path = user/'padui_textures.json'
    actifs = json.loads(actifs_path.read_text()) if actifs_path.exists() else {}
    source = BNP(client/'jungle_tiles.bnp')
    resultat = {'version': 4, 'description': 'Sol detaille et lointain assorti au profil ; transitions natives',
                'terrain': 'res://modeles/silan/terrain.gltf', 'sha256_terrain': sha256(terrain),
                'binaire': 'res://modeles/silan/'+gltf['buffers'][0]['uri'],
                'sha256_binaire': sha256(terrain.parent/gltf['buffers'][0]['uri']),
                'source_utilisateur': str(user), 'index_paquets': str(index_path),
                'sha256_index': sha256(index_path), 'jeu_actif_client': actifs.get('jeu'),
                'pas_table': CASE, 'textures': [], 'masques': [], 'zones': {}, 'ambigues': [],
                'reference_transitions': 'https://github.com/ryzom/ryzomcore/blob/core4/nel/src/3d/patch.cpp'}
    images_tuiles = []
    images_profil = {}
    for i, nom in enumerate(noms):
        entree = next((p for p in (nom+'_sp.dds', nom+'.dds') if p in source.entries), None)
        if entree is None:
            raise ValueError('Tuile native absente : '+nom)
        with Image.open(io.BytesIO(source.read(entree))) as image:
            native = image.convert('RGB')
        choix, conflits = source_personnalisee(entree, candidats, lots)
        if conflits:
            resultat['ambigues'].append({'texture': entree, 'candidats': conflits})
        detail = {'numero': i, 'nom': nom, 'archive': 'jungle_tiles.bnp', 'entree': entree,
                  'taille_native': list(native.size), 'personnalisee': None}
        if choix:
            with Image.open(choix) as image:
                image = image.convert('RGB')
            detail['personnalisee'] = {'source': str(choix), 'sha256': sha256(choix),
                                      'taille': list(image.size), 'paquets_candidats': lots[cle(entree)]}
        else:
            image = native
        images_profil[nom] = image
        if any(im.width > TAILLE or im.height > TAILLE for im in (native, image)):
            raise ValueError('Source plus grande que les cases prevues, ne pas reduire silencieusement : '+entree)
        chemin_origine = 'res://modeles/silan/sol_detail/tuiles_origine/'+nom+'.png'
        chemin_profil = 'res://modeles/silan/sol_detail/tuiles_personnalisees/'+nom+'.png' if choix else chemin_origine
        detail.update(image_origine=chemin_origine, image_personnalisee=chemin_profil)
        images_tuiles.append((root/chemin_origine.removeprefix('res://'), native))
        if choix:
            images_tuiles.append((root/chemin_profil.removeprefix('res://'), image))
        resultat['textures'].append(detail)
    dossier = root/'modeles/silan/sol_detail'
    images = images_tuiles
    for i, nom in enumerate(noms_masques):
        entree = entree_printemps(source, nom)
        with Image.open(io.BytesIO(source.read(entree))) as raw:
            masque = raw.getchannel('A')
        chemin = 'res://modeles/silan/sol_detail/masques/'+nom+'.png'
        resultat['masques'].append({'numero': i, 'nom': nom, 'archive': 'jungle_tiles.bnp',
                                    'entree': entree, 'image': chemin})
        images.append((root/chemin.removeprefix('res://'), masque))
    ancien = TerrainTextures(source=source, bank=bank) if convertir else None
    lointain = TerrainTextures(source=source, bank=bank, images=images_profil) if convertir else None
    for nom, patches in zones:
        stem = Path(nom).stem
        table = table_zone(patches, bank, numeros)
        chemin = 'res://modeles/silan/sol/'+stem+'.png'
        originale = root/chemin.removeprefix('res://')
        with Image.open(originale) as image:
            taille_origine = image.width
            if image.height != taille_origine:
                raise ValueError('Atlas natif non carre : '+nom)
        resultat['zones'][chemin] = {'indices': 'res://modeles/silan/sol_detail/indices/'+stem+'.png',
                                     'transitions': [], 'taille_atlas_origine': taille_origine, 'patches': len(patches),
                                     'lointain_personnalise': 'res://modeles/silan/sol_detail/lointain_personnalise/'+stem+'.png'}
        images.append((dossier/'indices'/(stem+'.png'), table))
        for couche in (1,2):
            nom_dossier = 'transitions_'+str(couche)
            chemin_table = 'res://modeles/silan/sol_detail/'+nom_dossier+'/'+stem+'.png'
            resultat['zones'][chemin]['transitions'].append(chemin_table)
            images.append((dossier/nom_dossier/(stem+'.png'),
                           table_zone(patches, bank, numeros, couche, numeros_masques)))
        if convertir:
            # Memes atlas, dimensions et UV pour F9 et le lointain ; seul leur
            # contenu change. Aucune regeneration du relief ni des collisions.
            ancien.zone(patches, stem, root/'modeles/silan/sol')
            lointain.zone(patches, stem, dossier/'lointain_personnalise', reduction=2, etendre=True)
    if ancien is not None and ancien.missing:
        raise ValueError('Diffuses natives absentes : '+str(sorted(ancien.missing)))
    if convertir:
        for cible, image in images:
            sauver_image(cible, image)
        destination = root/'donnees/silan/sol_detail.json'
        destination.parent.mkdir(parents=True, exist_ok=True)
        contenu = json.dumps(resultat, ensure_ascii=False, indent=2)+'\n'
        if not destination.exists() or destination.read_text() != contenu:
            temporaire = destination.with_suffix('.tmp')
            temporaire.write_text(contenu)
            temporaire.replace(destination)
    return resultat


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--convertir', action='store_true')
    args = parser.parse_args()
    r = preparer(convertir=args.convertir)
    nombre = sum(t['personnalisee'] is not None for t in r['textures'])
    print('%d zones ; %d diffuses natives, %d avec remplacement PadUI ; %d masques, rotations et deux transitions' % (
        len(r['zones']), len(r['textures']), nombre, len(r['masques'])), flush=True)
    print('Profil prepare.' if args.convertir else 'Lecture seule ; ajouter --convertir pour ecrire les fichiers.')


if __name__ == '__main__':
    main()
