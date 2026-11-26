"""Maillage conforme aux liaisons natives CPatchConnect / CBorderVertex.

Les grilles interieures et leurs UV sont conserves. Les bords des grands
patches recoivent les sommets de leurs voisins 1:2/1:4 ; les sommets declares
communs par NeL partagent ensuite exactement leur position.
"""
from collections import defaultdict
import copy
import hashlib
import json
from pathlib import Path

import numpy as np

ATTRIBUTS = {'POSITION': 3, 'NORMAL': 3, 'COLOR_0': 3, 'TEXCOORD_0': 2}
VERSION = 2


def indices_bord(patch, bord, divisions):
    grille = np.arange((divisions+1)**2).reshape(divisions+1,divisions+1)
    return [grille[:,0],grille[-1,:],grille[::-1,-1],grille[0,::-1]][bord]+patch*(divisions+1)**2


class MaillageConforme:
    def __init__(self, zones, tableaux, divisions=8, origine=(0,0,0)):
        self.zones = zones
        self.tableaux = tableaux
        self.n = divisions
        self.origine = np.asarray(origine)
        self.par_zone = {z['id']: i for i,z in enumerate(zones)}
        self.parents = {}
        self.ajouts = [{a: [] for a in ATTRIBUTS} for _ in zones]
        self.coupures = [dict() for _ in zones]
        self.bords_subdivises = [[] for _ in zones]
        self.liaisons = []
        self.rapport = {'version': VERSION, 'divisions': divisions, 'liaisons_1_vers_1': 0,
                        'liaisons_multiples': 0, 'zones_voisines_absentes': 0,
                        'fente_max_avant_metres': 0.0}

    def valeur(self, ref, attribut='POSITION'):
        zone,sommet = ref
        base = self.tableaux[zone][attribut]
        return base[sommet] if sommet < len(base) else self.ajouts[zone][attribut][sommet-len(base)]

    def affecter(self, ref, attribut, valeur):
        zone,sommet = ref
        base = self.tableaux[zone][attribut]
        if sommet < len(base):
            base[sommet] = valeur
        else:
            self.ajouts[zone][attribut][sommet-len(base)] = valeur

    def trouver(self, ref):
        parent = self.parents.setdefault(ref,ref)
        if parent != ref:
            self.parents[ref] = self.trouver(parent)
        return self.parents[ref]

    def unir(self, a, b):
        a,b = self.trouver(a),self.trouver(b)
        if a != b:
            self.parents[max(a,b)] = min(a,b)

    def ajouter(self, zone, valeurs):
        ref = (zone,len(self.tableaux[zone]['POSITION'])+len(self.ajouts[zone]['POSITION']))
        for a in ATTRIBUTS:
            self.ajouts[zone][a].append(np.asarray(valeurs[a],dtype=np.float64).copy())
        return ref

    def bord(self, zone, patch, bord):
        return [(zone,int(i)) for i in indices_bord(patch,bord,self.n)]

    def coins(self):
        # Les identifiants de sommets sont propres a chaque zone ; les tables
        # CBorderVertex donnent les equivalences entre zones, sans seuil spatial.
        sommets = {}
        for zi,z in enumerate(self.zones):
            for pi,c in enumerate(z['connects']):
                coins = [self.bord(zi,pi,b)[0] for b in range(4)]
                for identifiant,ref in zip(c['base_vertices'],coins):
                    cle = (z['id'],identifiant)
                    if cle in sommets:
                        self.unir(sommets[cle],ref)
                    else:
                        sommets[cle] = ref
        for z in self.zones:
            for courant,autre_zone,autre in z['border_vertices']:
                a,b = (z['id'],courant),(autre_zone,autre)
                if a in sommets and b in sommets:
                    self.unir(sommets[a],sommets[b])

    def preparer_bords(self):
        self.coins()
        vus = set()
        for zi,z in enumerate(self.zones):
            for pi,c in enumerate(z['connects']):
                for ei,b in enumerate(c['edges']):
                    m = b['n']
                    if m in (0,5):
                        continue
                    if b['zone'] not in self.par_zone:
                        self.rapport['zones_voisines_absentes'] += 1
                        continue
                    zj = self.par_zone[b['zone']]
                    voisins = [self.bord(zj,b['next'][k],b['edge'][k])[::-1] for k in range(m)]
                    a = self.bord(zi,pi,ei)
                    if m == 1:
                        cle = tuple(sorted(((zi,pi,ei),(zj,b['next'][0],b['edge'][0]))))
                        if cle in vus:
                            continue
                        vus.add(cle)
                        q = voisins[0]
                        for x,y in zip(a,q):
                            self.unir(x,y)
                        self.rapport['liaisons_1_vers_1'] += 1
                    else:
                        q = list(voisins[0])
                        for suivant in voisins[1:]:
                            self.unir(q[-1],suivant[0])
                            q.extend(suivant[1:])
                        chaine = []
                        for k,ref in enumerate(q):
                            t = k/m
                            bas = min(int(t),self.n-1)
                            fraction = t-bas
                            if k % m == 0:
                                courant = a[k//m]
                            else:
                                valeurs = {attr: self.valeur(a[bas],attr)*(1-fraction)+self.valeur(a[bas+1],attr)*fraction
                                           for attr in ATTRIBUTS}
                                valeurs['POSITION'] = self.valeur(ref).copy()
                                courant = self.ajouter(zi,valeurs)
                            self.unir(courant,ref)
                            chaine.append(courant)
                        for k in range(self.n):
                            self.coupures[zi][(a[k][1],a[k+1][1])] = [v[1] for v in chaine[k*m+1:(k+1)*m]]
                        self.bords_subdivises[zi].append([pi,ei,[v[1] for v in chaine]])
                        self.rapport['liaisons_multiples'] += 1
                    # Une orientation erronee des liaisons ne doit pas souder
                    # des patches sans rapport. Les extremites doivent coincider.
                    extremites = max(np.linalg.norm(self.valeur(a[k])-self.valeur(q[j]))
                                     for k,j in ((0,0),(-1,-1)))
                    if extremites > 0.1:
                        raise ValueError(f'Liaison native mal orientee : zone {z["id"]}, patch {pi}, bord {ei} ({extremites} m)')
                    t = np.linspace(0,self.n,len(q))
                    bas = np.minimum(t.astype(int),self.n-1)
                    f = (t-bas)[:,None]
                    pa = np.array([self.valeur(r) for r in a])
                    pq = np.array([self.valeur(r) for r in q])
                    ecart = float(np.max(np.linalg.norm(pa[bas]*(1-f)+pa[bas+1]*f-pq,axis=1)))
                    self.rapport['fente_max_avant_metres'] = max(self.rapport['fente_max_avant_metres'],ecart)
                    self.liaisons.append((zi,pi,ei,q))

    def souder(self):
        groupes = defaultdict(list)
        for ref in self.parents:
            groupes[self.trouver(ref)].append(ref)
        deplacement = 0.0
        for refs in groupes.values():
            if len(refs) < 2:
                continue
            p = np.mean([self.valeur(r) for r in refs],axis=0).astype('<f4')
            normales = np.array([self.valeur(r,'NORMAL') for r in refs])
            moyenne = np.mean(normales,axis=0)
            longueur = np.linalg.norm(moyenne)
            # Lisser les pentes continues ; conserver les normales des cassures.
            lisser = longueur > 0 and np.all(normales @ (moyenne/longueur) > 0.866)
            for ref in refs:
                deplacement = max(deplacement,float(np.linalg.norm(self.valeur(ref)-p)))
                self.affecter(ref,'POSITION',p.copy())
                if lisser:
                    self.affecter(ref,'NORMAL',(moyenne/longueur).copy())
        self.rapport['deplacement_max_sommets_existants_metres'] = deplacement
        self.rapport['groupes_soudes'] = sum(len(r)>1 for r in groupes.values())

    def trianguler(self):
        from nel import evaluate
        for zi,arrays in enumerate(self.tableaux):
            coupures = self.coupures[zi]
            resultat = []
            def chaine(a,b):
                if (a,b) in coupures:
                    return coupures[a,b]
                return coupures.get((b,a),[])[::-1]
            for pi,patch in enumerate(self.zones[zi]['patches']):
                courbe = None
                for y in range(self.n):
                    for x in range(self.n):
                        a = pi*(self.n+1)**2+y*(self.n+1)+x
                        b,c,d = a+self.n+1,a+self.n+2,a+1
                        coins = [a,b,c,d]
                        decoupes = [chaine(u,v) for u,v in zip(coins,coins[1:]+coins[:1])]
                        if not any(decoupes):
                            resultat.extend([(a,b,d),(d,b,c)])
                            continue
                        # Refaire la cellule entiere autour d'un vrai point de
                        # Bezier. Un eventail depuis l'ancien sommet oppose
                        # produit des triangles retournes sur les bords courbes.
                        if courbe is None:
                            courbe = evaluate(patch['controls'],self.n*2)
                        p = courbe[2*y+1,2*x+1]-self.origine
                        valeurs = {attr: np.mean([self.valeur((zi,v),attr) for v in coins],axis=0)
                                   for attr in ATTRIBUTS}
                        valeurs['POSITION'] = np.array([p[0],p[2],-p[1]])
                        centre = self.ajouter(zi,valeurs)[1]
                        polygone = [v for k,coin in enumerate(coins) for v in [coin,*decoupes[k]]]
                        resultat.extend((centre,u,v) for u,v in zip(polygone,polygone[1:]+polygone[:1]))
            arrays['indices'] = np.asarray(resultat,dtype='<u4').reshape(-1)
            for attr in ATTRIBUTS:
                if self.ajouts[zi][attr]:
                    arrays[attr] = np.concatenate([arrays[attr],np.asarray(self.ajouts[zi][attr])]).astype('<f4')
            normales = arrays['NORMAL']
            normales /= np.maximum(np.linalg.norm(normales,axis=1,keepdims=True),1e-12)
        self.rapport['sommets_ajoutes'] = sum(len(a['POSITION']) for a in self.ajouts)
        self.rapport['triangles_apres'] = sum(len(a['indices'])//3 for a in self.tableaux)

    def appliquer(self):
        self.preparer_bords()
        self.souder()
        self.trianguler()
        self.rapport.update(verifier(self.zones,self.tableaux,self.bords_subdivises,self.n))
        return self.rapport


def lire_tableaux(document, binaire):
    def lire(numero):
        a = document['accessors'][numero]
        v = document['bufferViews'][a['bufferView']]
        n = {'SCALAR':1,'VEC2':2,'VEC3':3}[a['type']]
        dtype = {5126:'<f4',5125:'<u4'}[a['componentType']]
        if v.get('byteStride',n*4) != n*4:
            raise ValueError('Stride glTF non pris en charge')
        return np.frombuffer(binaire,dtype=dtype,count=a['count']*n,
                             offset=v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(a['count'],n).copy()
    tableaux = []
    for mesh in document['meshes']:
        if len(mesh['primitives']) != 1 or set(mesh['primitives'][0]['attributes']) != set(ATTRIBUTS):
            raise ValueError('Disposition du terrain glTF non prise en charge')
        p = mesh['primitives'][0]
        a = {attr:lire(p['attributes'][attr]) for attr in ATTRIBUTS}
        a['indices'] = lire(p['indices']).reshape(-1)
        tableaux.append(a)
    return tableaux


def verifier(zones, tableaux, bords_subdivises, divisions):
    """Compare les vrais segments des triangles, y compris les liaisons 1:2/4."""
    par_zone = {z['id']:i for i,z in enumerate(zones)}
    bords = [{(p,e):np.asarray(v,dtype=int) for p,e,v in lignes} for lignes in bords_subdivises]
    edges = []
    for a in tableaux:
        t = a['indices'].reshape(-1,3).astype(np.uint64)
        pairs = np.concatenate([t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]])
        keys = (np.minimum(pairs[:,0],pairs[:,1])<<np.uint64(32)) | np.maximum(pairs[:,0],pairs[:,1])
        edges.append(np.unique(keys))
    def bord(zi,p,e):
        return bords[zi].get((p,e),indices_bord(p,e,divisions))
    def segments_presents(zi,chaine):
        a,b = np.asarray(chaine[:-1],dtype=np.uint64),np.asarray(chaine[1:],dtype=np.uint64)
        keys = (np.minimum(a,b)<<np.uint64(32)) | np.maximum(a,b)
        places = np.searchsorted(edges[zi],keys)
        if np.any(places >= len(edges[zi])) or not np.array_equal(edges[zi][places],keys):
            raise ValueError('Un bord raccorde contient encore une jonction en T dans ses triangles')
    ecart = 0.0
    nombre = 0
    for zi,z in enumerate(zones):
        for pi,c in enumerate(z['connects']):
            for ei,b in enumerate(c['edges']):
                if b['n'] in (0,5) or b['zone'] not in par_zone:
                    continue
                zj = par_zone[b['zone']]
                gros = bord(zi,pi,ei)
                segments_presents(zi,gros)
                for k in range(b['n']):
                    petit = bord(zj,b['next'][k],b['edge'][k])[::-1]
                    segments_presents(zj,petit)
                    partie = gros[k*divisions:(k+1)*divisions+1]
                    if len(partie) != len(petit):
                        raise ValueError('Les voisins ne partagent pas les memes subdivisions')
                    a = tableaux[zi]['POSITION'][partie]
                    q = tableaux[zj]['POSITION'][petit]
                    ecart = max(ecart,float(np.max(np.linalg.norm(a-q,axis=1))))
                    nombre += 1
    if ecart != 0.0:
        raise ValueError(f'Les raccords ne sont pas fermes : {ecart} m')
    return {'segments_bords_verifies':nombre*divisions,'fente_max_apres_metres':ecart}


def encoder(document, tableaux, zones, conforme):
    document = copy.deepcopy(document)
    document['bufferViews'] = []
    document['accessors'] = []
    binaire = bytearray()
    def ajouter(arr,typ,comp,target):
        while len(binaire)%4:
            binaire.append(0)
        arr = np.ascontiguousarray(arr)
        view = len(document['bufferViews'])
        document['bufferViews'].append({'buffer':0,'byteOffset':len(binaire),'byteLength':arr.nbytes,'target':target})
        binaire.extend(arr.tobytes())
        a = {'bufferView':view,'componentType':comp,'count':len(arr),'type':typ}
        if typ == 'VEC3':
            a.update(min=arr.min(axis=0).tolist(),max=arr.max(axis=0).tolist())
        document['accessors'].append(a)
        return len(document['accessors'])-1
    for zi,(mesh,a,z) in enumerate(zip(document['meshes'],tableaux,zones)):
        p = mesh['primitives'][0]
        p['attributes'] = {attr:ajouter(a[attr],'VEC'+str(n),5126,34962) for attr,n in ATTRIBUTS.items()}
        p['indices'] = ajouter(a['indices'],'SCALAR',5125,34963)
        mesh.setdefault('extras',{})['raccords_silan'] = {
            'divisions':conforme.n,'sommets_grille':len(z['patches'])*(conforme.n+1)**2,
            'bords_subdivises':conforme.bords_subdivises[zi]}
    document['buffers'][0]['byteLength'] = len(binaire)
    document.setdefault('extras',{})['raccords_silan'] = conforme.rapport
    return document,bytes(binaire)


def corriger(root, archive, origine, convertir=False):
    from nel import read_zone
    root = Path(root)
    chemin = root/'modeles/silan/terrain.gltf'
    d = json.loads(chemin.read_text())
    rapport = d.get('extras',{}).get('raccords_silan')
    if rapport is not None:
        if rapport.get('version') != VERSION:
            raise ValueError('Version des raccords inconnue : reimporter le terrain natif')
        return rapport
    zones = [read_zone(archive.read(m['name'])) for m in d['meshes']]
    bin_path = chemin.parent/d['buffers'][0]['uri']
    data = bin_path.read_bytes()
    tableaux = lire_tableaux(d,data)
    n = int(np.sqrt(len(tableaux[0]['POSITION'])//len(zones[0]['patches'])))-1
    if n < 2:
        raise ValueError('Grille de terrain trop petite')
    # Refuser de souder un relief retouche ou un autre rangement de sommets.
    from nel import evaluate
    for z,a in zip(zones,tableaux):
        if len(a['POSITION']) != len(z['patches'])*(n+1)**2:
            raise ValueError('Grille du terrain non reconnue')
        cellules=np.arange(n)[:,None]*(n+1)+np.arange(n)[None,:]
        faces=np.stack([cellules,cellules+n+1,cellules+1,
                        cellules+1,cellules+n+1,cellules+n+2],axis=-1).reshape(-1)
        attendu_indices=np.concatenate([faces+i*(n+1)**2 for i in range(len(z['patches']))])
        if not np.array_equal(a['indices'],attendu_indices):
            raise ValueError('Les triangles different de la grille native, correction annulee')
        for i,p in enumerate(z['patches']):
            g = evaluate(p['controls'],n).reshape(-1,3)-origine
            attendu = np.stack([g[:,0],g[:,2],-g[:,1]],axis=1).astype('<f4')
            if not np.array_equal(a['POSITION'][i*(n+1)**2:(i+1)*(n+1)**2],attendu):
                raise ValueError('Le relief differe de la source native, correction annulee')
    conforme = MaillageConforme(zones,tableaux,n,origine)
    rapport = conforme.appliquer()
    rapport['sha256_binaire_avant'] = hashlib.sha256(data).hexdigest()
    document,nouveau = encoder(d,tableaux,zones,conforme)
    if convertir:
        temp_bin = bin_path.with_name(bin_path.name+'.tmp')
        temp_gltf = chemin.with_name(chemin.name+'.tmp')
        temp_bin.write_bytes(nouveau)
        temp_gltf.write_text(json.dumps(document,ensure_ascii=False))
        temp_bin.replace(bin_path)
        temp_gltf.replace(chemin)
    return rapport
