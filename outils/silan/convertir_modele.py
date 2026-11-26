"""Adaptations locales du convertisseur existant, sans modifier sa source."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path.home()/'jeu'/'ryzom'/'ryzom-decors'))
import convertir

class Matrix:
    @staticmethod
    def Identity(n):
        return [[float(i==j) for j in range(n)] for i in range(n)]

convertir.nel.mathutils.Matrix=Matrix
def chaine(f):
    n=convertir.nel.r_uint32(f)
    data=f.read(n)
    try:return data.decode('utf-8')
    except UnicodeDecodeError:return data.decode('latin-1')
convertir.nel.r_lstring=chaine
convertir.convertir(sys.argv[1],sys.argv[2])
