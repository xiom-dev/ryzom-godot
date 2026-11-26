"""Reference de pixels du camp : composition directe des DDS client + PadUI.

Produit six PNG hors du projet, a comparer au resultat Godot avec
verifier_sol_detail_silan.gd -- /chemin/oracle. Ne lit pas les tables Godot.
"""
from pathlib import Path
import argparse,sys,json
import numpy as np
from PIL import Image,ImageDraw
root=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(root/'outils/silan'))
from nel import BNP,read_zone
from textures_terrain import TerrainTextures,nom_image,tourner

client=Path.home()/'.local/share/Ryzom/ryzom_live/data'
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--sortie',type=Path,default=Path('/tmp/silan-oracle-sol'))
out=parser.parse_args().sortie
out.mkdir(parents=True,exist_ok=True)
raw=BNP(client/'newbieland_zones.bnp')
patches=read_zone(raw.read('74_cm.zonel'))['patches']
manifest=json.loads((root/'donnees/silan/sol_detail.json').read_text())
sources={e['nom']:e for e in manifest['textures']}

class Profil(TerrainTextures):
    def tile(self,idx,flags):
        info=self.bank[idx];nom=nom_image(info['diffuse'])
        e=sources[nom]
        chemin=e['personnalisee']['source'] if e['personnalisee'] else None
        if chemin is None:return super().tile(idx,flags)
        key=(idx,flags&0xc3)
        if key in self.cache:return self.cache[key]
        with Image.open(chemin) as raw:im=raw.convert('RGB')
        if '-256-' in nom:
            q=(flags>>6)&3;x,y=[(0,0),(0,1),(1,1),(1,0)][q]
            w,h=im.size;im=im.crop((x*w//2,y*h//2,(x+1)*w//2,(y+1)*h//2))
        im=tourner(im.resize((128,128),Image.Resampling.LANCZOS),flags&3)
        self.cache[key]=im
        return im

for profil,composeur in enumerate((TerrainTextures(client),Profil(client))):
    for numero in (28,41,47):
        p=patches[numero];image=Image.new('RGB',(p['s']*128,p['t']*128));avant=image.copy()
        for i,row in enumerate(p['tiles']):
            dest=(i%p['s']*128,i//p['s']*128)
            image.paste(composeur.image_tuile(row),dest)
            # Ancien assemblage : couche 0, sans sa rotation.
            avant.paste(composeur.tile(int(row[1]),int(row[0])&~3),dest)
        image.save(out/('74_cm_%d_%d.png'%(numero,profil)))
        if numero==41 and profil:
            im=Image.new('RGB',(1024,540),(30,30,30))
            im.paste(avant.resize((512,512)),(0,28));im.paste(image.resize((512,512)),(512,28))
            d=ImageDraw.Draw(im);d.text((8,8),'Avant : diffuse de base',(255,255,255));d.text((520,8),'Avec les transitions natives',(255,255,255))
            im.save(out/'comparaison.png')
print('6 oracles DDS produits, patch 74_cm : 28, 41, 47 ; deux profils.')
