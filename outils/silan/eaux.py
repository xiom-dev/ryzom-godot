"""Geometrie 2D des CWaterShape : SHAP, PolyPtr, version, CPolygon2D.

La suite du fichier contient les textures et reglages du moteur NeL ; elle
est conservee dans la source, mais le rendu Godot utilise un materiau adapte.
"""
from nel import Reader, string

def read_water(data):
    r=Reader(data)
    if data[:4]!=b'SHAP':raise ValueError('Pas un shape')
    r.skip(4)
    r.unpack('Q') # PolyPtr id
    if string(r)!='CWaterShape':raise ValueError('Pas un CWaterShape')
    version=r.unpack('B')
    if version not in (2,4):raise ValueError('Version CWaterShape non validee')
    assert r.unpack('B')==0 # polygon version
    n=r.unpack('I')
    if not 3<=n<=1000:raise ValueError('Polygone eau incorrect')
    return [r.unpack('2f') for _ in range(n)]
