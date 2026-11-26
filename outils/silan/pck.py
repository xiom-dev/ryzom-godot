#!/usr/bin/env python3
"""Lecteur minimal des paquets Godot (.pck), lecture seule.

Format (Godot 4.x) : en-tete de 40 octets '<4s5IQQ' ->
magic 'GDPC', version du format, version majeure/mineure/revision du moteur,
drapeaux du paquet, file_base, dir_offset. A dir_offset : uint32 nombre de
fichiers, puis par fichier : uint32 longueur du chemin (complete de NUL),
chemin, uint64 position, uint64 taille, 16 octets md5, uint32 drapeaux.
Les positions du repertoire sont relatives a file_base quand le drapeau
0x2 du paquet (en-tete) est pose. Drapeau par entree : 0x1 = chiffre.
"""

import os
import struct

ENTETE = struct.Struct("<4s5IQQ")
MAGIE = b"GDPC"
FORMAT_ATTENDU = 4
DRAPEAU_RELATIF = 0x2  # dans l'en-tete du paquet : positions relatives a file_base


def _lire_entete(f):
    brut = f.read(ENTETE.size)
    if len(brut) != ENTETE.size:
        raise ValueError("fichier trop court pour un .pck")
    champs = ENTETE.unpack(brut)
    if champs[0] != MAGIE:
        raise ValueError("pas un paquet Godot (magic %r)" % champs[0])
    if champs[1] != FORMAT_ATTENDU:
        raise ValueError("version de format .pck non prise en charge : %d" % champs[1])
    _, _, _, _, _, drapeaux, file_base, dir_offset = champs
    return drapeaux, file_base, dir_offset


def lister(chemin):
    """Liste des fichiers du paquet : [{chemin, position, taille, md5}]."""
    entrees = []
    with open(chemin, "rb") as f:
        drapeaux, file_base, dir_offset = _lire_entete(f)
        f.seek(dir_offset)
        (nombre,) = struct.unpack("<I", f.read(4))
        for _ in range(nombre):
            (longueur,) = struct.unpack("<I", f.read(4))
            brut = f.read(longueur)
            nom = brut.split(b"\0", 1)[0].decode("utf-8")
            position, taille = struct.unpack("<QQ", f.read(16))
            md5 = f.read(16)
            (drapeau,) = struct.unpack("<I", f.read(4))
            if drapeaux & DRAPEAU_RELATIF:
                position += file_base
            entrees.append({"chemin": nom, "position": position, "taille": taille, "md5": md5.hex()})
    return entrees


# Repertoire du dernier paquet lu (cle : chemin et date de modification).
_INDEX = {}


def _index(chemin):
    cle = (os.path.abspath(chemin), os.stat(chemin).st_mtime_ns)
    if cle not in _INDEX:
        _INDEX.clear()
        _INDEX[cle] = {e["chemin"]: e for e in lister(chemin)}
    return _INDEX[cle]


def lire(chemin, nom):
    """Contenu d'un fichier du paquet (repertoire lu une seule fois)."""
    entree = _index(chemin).get(nom)
    if entree is None:
        raise KeyError(nom)
    with open(chemin, "rb") as f:
        f.seek(entree["position"])
        return f.read(entree["taille"])
