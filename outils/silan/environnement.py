"""Acces aux lecteurs Python purs de Pynel installes avec RyzTart.

Ne copie ni ne modifie le paquet. Le chemin ajoute pour l'import est retire
ensuite ; les autres dependances continuent a utiliser le Python courant.
"""
import importlib
from pathlib import Path
import sys


def module_pynel(nom):
    try:
        return importlib.import_module('pynel.' + nom)
    except ModuleNotFoundError as error:
        if error.name != 'pynel':
            raise
    racine = Path.home() / '.local/share/Ryztart/lib'
    installations = sorted(racine.glob('python*/site-packages/pynel/__init__.py'))
    if len(installations) != 1:
        raise ModuleNotFoundError(
            'Pynel introuvable ou plusieurs installations : utiliser le Python de RyzTart.')
    site = str(installations[0].parent.parent)
    sys.path.append(site)
    try:
        return importlib.import_module('pynel.' + nom)
    finally:
        sys.path.remove(site)
