#!/usr/bin/env python3
"""Prepare les reflets natifs du village sans reconvertir sa geometrie.

Sans --convertir : inventaire uniquement. La preparation ne modifie pas
le glTF de reference des lightmaps, ni le lot Karavan deja valide.
"""
import argparse
from preparer_reflets_camp_silan import preparer


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--convertir',action='store_true')
    args=p.parse_args()
    r=preparer(convertir=args.convertir,lot='village',
        scenes=['res://modeles/silan/ge_newbieland_starting_village.gltf'])
    print(sum(len(m['materiaux']) for m in r['modeles'].values()),'materiaux avec reflets,',len(r['textures']),'images natives')
    print('Reflets du village prepares.' if args.convertir else 'Lecture seule ; ajouter --convertir pour ecrire.')


if __name__=='__main__':main()
