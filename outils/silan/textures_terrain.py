"""Atlas des textures natives du sol, saison printemps.

Les trois couches diffuses et leurs masques sont composees avant reduction.
Les lumels, le bruit geometrique et la microvegetation restent a porter.
"""
from pathlib import Path
import io
import math
from collections import OrderedDict
import numpy as np
from PIL import Image
from nel import BNP, read_bank


def nom_image(chemin):
    return Path(chemin.replace('\\', '/')).stem.lower()


def entree_printemps(archive, nom):
    entree = next((n for n in (nom+'_sp.dds', nom+'.dds') if n in archive.entries), None)
    if entree is None:
        raise ValueError('Texture native absente : '+nom)
    return entree


def quart_tuile(nom, flags):
    return (flags >> 6) & 3 if '-256-' in nom else 4


def tourner(image, rotation):
    # Orientation CCW dans le repere (S,T) des patches NeL.
    return image.transpose([Image.Transpose.ROTATE_90, Image.Transpose.ROTATE_180,
                            Image.Transpose.ROTATE_270][rotation-1]) if rotation else image


class TerrainTextures:
    def __init__(self, client=None, *, source=None, bank=None, images=None):
        self.archive = source if source is not None else BNP(client/'jungle_tiles.bnp')
        if bank is None:
            _,bank=read_bank(BNP(client/'jungle_bank.bnp').read('jungle.smallbank'))
        self.bank = bank
        self.images = images or {}
        self.cache={}
        self.missing=set()
        self.masques={}
        self.compositions=OrderedDict()

    def tile(self, idx, flags):
        key=(idx,flags&0xc3)
        if key in self.cache:return self.cache[key]
        info=self.bank[idx]
        stem=nom_image(info['diffuse'])
        name=stem+'_sp.dds'
        if name not in self.archive.entries:
            name=stem+'.dds'
        if stem in self.images:
            im=self.images[stem].convert('RGB')
        elif name not in self.archive.entries:
            self.missing.add(stem)
            im=Image.new('RGB',(128,128),(128,128,128))
        else:
            with Image.open(io.BytesIO(self.archive.read(name))) as raw:
                im=raw.convert('RGB')
        if '-256-' in stem:
            # Sous-case 256 : A,B,C,D autour du carre.
            q=(flags>>6)&3
            x,y=[(0,0),(0,1),(1,1),(1,0)][q]
            w,h=im.size
            im=im.crop((x*w//2,y*h//2,(x+1)*w//2,(y+1)*h//2))
        im=im.resize((128,128),Image.Resampling.LANCZOS)
        im=tourner(im,flags&3)
        self.cache[key]=im
        return self.cache[key]

    def masque(self, idx, rotation):
        nom=nom_image(self.bank[idx]['alpha'])
        key=(nom,rotation)
        if key not in self.masques:
            with Image.open(io.BytesIO(self.archive.read(entree_printemps(self.archive,nom)))) as raw:
                # Le RGB des DDS de transition est blanc : le motif est dans A.
                im=raw.getchannel('A')
            im=im.resize((128,128),Image.Resampling.BILINEAR)
            self.masques[key]=tourner(im,rotation)
        return self.masques[key]

    def compose(self, row):
        key=tuple(map(int,row))
        if key in self.compositions:
            self.compositions.move_to_end(key)
            return self.compositions[key]
        im=self.image_tuile(key)
        resultat=np.asarray(im.resize((8,8),Image.Resampling.LANCZOS))
        self.compositions[key]=resultat
        if len(self.compositions)>8192:
            self.compositions.popitem(last=False)
        return resultat

    def image_tuile(self, row):
        key=tuple(map(int,row))
        flags,idx,_,_=key
        im=self.tile(idx,flags).copy()
        for couche in (1,2):
            idx=key[couche+1]
            if idx==65535:continue
            rotation=(flags>>(couche*2))&3
            alpha_rotation=(rotation+(self.bank[idx]['flags']&15))&3
            im.paste(self.tile(idx,rotation), (0,0), self.masque(idx,alpha_rotation))
        return im

    def zone(self, patches, name, folder, *, reduction=1, etendre=False):
        columns=math.ceil(math.sqrt(len(patches)))
        size=2**math.ceil(math.log2(columns*130))
        atlas=np.zeros((size,size,3),dtype=np.uint8)
        uv=[]
        for i,p in enumerate(patches):
            x=(i%columns)*130+1;y=(i//columns)*130+1
            tiles=p['tiles'].reshape(p['t'],p['s'],4)
            for t in range(p['t']):
                for s in range(p['s']):
                    flags,idx,_,_=map(int,tiles[t,s])
                    if idx==65535:continue
                    atlas[y+t*8:y+(t+1)*8,x+s*8:x+(s+1)*8]=self.compose(tiles[t,s])
            # Un pixel de debord pour limiter les coutures au filtrage.
            w,h=p['s']*8,p['t']*8
            atlas[y-1,x:x+w]=atlas[y,x:x+w];atlas[y+h,x:x+w]=atlas[y+h-1,x:x+w]
            atlas[y-1:y+h+1,x-1]=atlas[y-1:y+h+1,x]
            atlas[y-1:y+h+1,x+w]=atlas[y-1:y+h+1,x+w-1]
            if etendre:
                # Le lointain filtre des mipmaps. Ne pas laisser les parties
                # inutilisees des cases des petits patches noircir leurs bords.
                atlas[y-1:y+129,x-1:x+129]=np.pad(
                    atlas[y:y+h,x:x+w],((1,129-h),(1,129-w),(0,0)),mode='edge')
            uv.append((x,y,w,h,size))
        folder.mkdir(parents=True,exist_ok=True)
        cible=folder/(name+'.png')
        image=Image.fromarray(atlas)
        if reduction!=1:
            # Les coordonnees UV sont normalisees : le rangement reste identique.
            image=image.resize((size//reduction,size//reduction),Image.Resampling.BOX)
        if cible.exists():
            with Image.open(cible) as ancien:
                if ancien.mode==image.mode and ancien.size==image.size and ancien.tobytes()==image.tobytes():
                    return uv
        image.save(cible)
        return uv
