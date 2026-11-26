"""Lecteurs minimaux BNP / zones NeL, sans modifier les donnees du client.

Formats confrontes aux serialiseurs officiels CZone et CPatch (AGPL-3.0).
https://github.com/ryzom/ryzomcore/blob/core4/nel/src/3d/zone.cpp
https://github.com/ryzom/ryzomcore/blob/core4/nel/src/3d/patch.cpp
"""
from pathlib import Path
import struct
import numpy as np


class BNP:
    def __init__(self, path):
        self.path = Path(path)
        self.entries = {}
        with self.path.open('rb') as f:
            f.seek(-4, 2)
            offset, = struct.unpack('<I', f.read(4))
            f.seek(offset)
            count, = struct.unpack('<I', f.read(4))
            for _ in range(count):
                length = f.read(1)[0]
                name = f.read(length).decode('latin-1')
                size, pos = struct.unpack('<II', f.read(8))
                if pos + size > offset:
                    raise ValueError(f'Entree BNP hors fichier : {name}')
                self.entries[name.lower()] = (name, size, pos)

    def read(self, name):
        _, size, pos = self.entries[name.lower()]
        with self.path.open('rb') as f:
            f.seek(pos)
            return f.read(size)


class Reader:
    def __init__(self, data):
        self.data, self.pos = data, 0

    def unpack(self, fmt):
        size = struct.calcsize('<' + fmt)
        result = struct.unpack_from('<' + fmt, self.data, self.pos)
        self.pos += size
        return result[0] if len(result) == 1 else result

    def skip(self, count):
        self.pos += count
        if self.pos > len(self.data):
            raise ValueError('Lecture apres la fin du fichier')

    def array(self, dtype, count):
        result = np.frombuffer(self.data, dtype=dtype, count=count, offset=self.pos).copy()
        self.skip(result.nbytes)
        return result


def read_zone(data):
    r = Reader(data)
    version = r.unpack('B')
    if version not in (4, 5) or data[1:5] != b'ZONE':
        raise ValueError('Zone non supportee')
    r.skip(4)
    zone_id = r.unpack('H')
    assert r.unpack('B') == 0  # CAABBox
    bbox = r.unpack('6f')
    bias = np.array(r.unpack('3f'))
    scale = r.unpack('f')
    vertices = r.unpack('I')
    borders = r.unpack('I')
    border_vertices = []
    for _ in range(borders):
        if r.unpack('B') != 0:
            raise ValueError('Version de CBorderVertex non prise en charge')
        border_vertices.append(r.unpack('3H'))
    count = r.unpack('I')
    patches = []
    for i in range(count):
        patch_version = r.unpack('B')
        if patch_version != 7:
            raise ValueError(f'CPatch version {patch_version} non supportee')
        controls = r.array('<i2', 48).reshape(16, 3) * scale + bias
        nt = r.unpack('I')
        tiles = r.array('<u2', nt * 4).reshape(nt, 4)
        nc = r.unpack('I')
        colors = r.array('<u2', nc)
        s, t = r.unpack('BB')
        if nt != s*t or nc != (s+1)*(t+1):
            raise ValueError(f'Ordres incoherents : {s}, {t}, {nt}, {nc}')
        r.skip(r.unpack('I'))  # compressed lumels
        noise, smooth, flags = r.unpack('BBB')
        r.skip(r.unpack('I') * 3)  # light influence : 2 light ids + weights
        patches.append(dict(controls=controls, tiles=tiles, colors=colors, s=s, t=t))
    if r.unpack('I') != count:
        raise ValueError('Nombre de PatchConnect incoherent : mauvais decodage')
    connects = []
    for _ in range(count):
        version_connect = r.unpack('B')
        if version_connect not in (0,1):
            raise ValueError('Version de CPatchConnect non prise en charge')
        if version_connect == 0:
            r.skip(2)
        error_size = r.unpack('f')
        base_vertices = r.unpack('4H')
        edges = []
        for _ in range(4):
            if r.unpack('B') != 0:
                raise ValueError('Version de CBindInfo non prise en charge')
            n = r.unpack('B')
            if n not in (0,1,2,4,5):
                raise ValueError('Nombre de voisins natifs incoherent')
            edges.append(dict(n=n, zone=r.unpack('H'), next=r.unpack('4H'), edge=r.unpack('4B')))
        connects.append(dict(base_vertices=base_vertices, edges=edges, error_size=error_size))
    return dict(id=zone_id, bbox=bbox, bias=bias, scale=scale, patches=patches,
                num_vertices=vertices, border_vertices=border_vertices, connects=connects)


def evaluate(controls, divisions=8):
    # Grille bicubique : A en (0,0), B en (0,1), C en (1,1), D en (1,0).
    a,b,c,d,ab,ba,bc,cb,cd,dc,da,ad,ia,ib,ic,id_ = controls
    grid = np.array([[a,ab,ba,b], [ad,ia,ib,bc], [da,id_,ic,cb], [d,dc,cd,c]])
    u = np.linspace(0,1,divisions+1)
    bernstein = np.array([(1-u)**3, 3*u*(1-u)**2, 3*u*u*(1-u), u**3]).T
    return np.einsum('si,tj,ijc->tsc',bernstein,bernstein,grid)


def string(r):
    n=r.unpack('I')
    if n>65536:raise ValueError('Chaine trop longue')
    data=r.data[r.pos:r.pos+n];r.skip(n)
    return data.decode('latin-1')


def read_bank(data):
    r=Reader(data)
    assert string(r)=='BANK'
    assert r.unpack('B')==4
    for _ in range(r.unpack('I')):
        assert r.unpack('B')==0
        string(r)
    string(r) # abs path
    for _ in range(r.unpack('I')):
        assert r.unpack('B')==0
        string(r)
        for _ in range(r.unpack('I')):string(r)
    sets=[]
    for _ in range(r.unpack('I')):
        version=r.unpack('B');assert version==5
        r.unpack('I');r.unpack('B');vegetation=string(r);r.skip(16*4)
        name=string(r)
        r.skip(r.unpack('I')*4);r.skip(r.unpack('I')*4)
        for _ in range(48):
            v=r.unpack('B');r.skip(4+(v==0))
        for _ in range(r.unpack('I')):string(r)
        for _ in range(4+48*3):
            assert r.unpack('B')==0
            r.skip(1+4+4)
            for _ in range(4):r.skip(r.unpack('I')*4)
        sets.append({'name':name,'vegetation':vegetation})
    tiles=[]
    for _ in range(r.unpack('I')):
        version=r.unpack('B');assert version in (2,3,4)
        flags=r.unpack('I')
        tiles.append({'flags':flags,'diffuse':string(r),'additive':string(r),'alpha':string(r)})
    assert r.pos==len(data),(r.pos,len(data))
    return sets,tiles
