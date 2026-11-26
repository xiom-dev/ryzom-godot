# Ryzom Godot Demo

> Reprise du 13 novembre 2026 : voir [SILAN.md](../SILAN.md) pour l'etat
> teste et les commandes actuelles. La note de Vibe ci-dessous decrit le
> pipeline prevu ; toutes ses commandes de conversion n'ont pas ete validees.

Démo jouable de Fairhaven dans le moteur Godot 4, utilisant les assets libres de Ryzom (CC-BY-SA 4.0).

## 📁 Structure du projet

```
ryzom/
├── models/              # Modèles 3D exportés depuis Patina (.glb)
│   ├── fairhaven/       # Bâtiments et décors de Fairhaven
│   ├── creatures/       # Créatures et Kamis
│   └── objects/         # Objets divers
├── textures/            # Textures (upscalées x2 ou originales)
├── animations/          # Animations exportées
├── scenes/              # Scènes Godot pré-construites
├── convert_patina_to_godot.py  # Script de conversion automatique
├── import_shape_to_glb.py      # Script Blender pour l'import/export
└── .gitignore
```

## 🛠 Outils utilisés

- **[Patina](https://github.com/ryzom/ryzom)** : Outil officiel pour manipuler les formats Ryzom (.shape, .bnp)
  - Workspace : `/home/ludo/jeu/ryzom/patina`
  - Documentation : [Ryzom Forgery Tools](https://github.com/ryzom/ryzom/tree/master/tools/forgery)

- **[Blender](https://www.blender.org/)** : Pour la conversion finale en .glb
  - Version recommandée : 3.6+

- **[Godot 4](https://godotengine.org/)** : Moteur de jeu
  - Version recommandée : 4.2+

## 🚀 Conversion des assets

### Méthode manuelle (testée)
1. Lancer **Patina**
2. Sélectionner le workspace : `/home/ludo/jeu/ryzom/patina`
3. Ouvrir le fichier `.shape` (ex: `fairhaven.shape`)
4. Exporter en `.glb` vers : `/home/ludo/jeu/ryzom/ryzom-godot/ryzom/models/fairhaven/`
   - Options : Embed textures, Y-Up, Export animations

### Méthode automatique
```bash
# Installer les dépendances
pip install --user pathlib

# Lancer la conversion de tous les .shape
python3 convert_patina_to_godot.py

# Avec un facteur d'échelle (ex: 0.01 pour réduire la taille)
python3 convert_patina_to_godot.py --scale 0.01

# Mode test (affiche les commandes sans exécuter)
python3 convert_patina_to_godot.py --dry-run

# Convertir uniquement les fichiers liés à Fairhaven
python3 convert_patina_to_godot.py --fairhaven-only
```

## 📜 Licences

### Assets Ryzom
- **Licence** : CC-BY-SA 4.0
- **Auteur** : Winch Gate Properties
- **Conditions** :
  - Attribution obligatoire (mention de Winch Gate)
  - Partage à l'identique (SA)
  - Pas d'utilisation commerciale

### Code source
- **Licence** : AGPL-3.0 (ou à définir)
- **Auteur** : Ludo (Xiom)

## 🎨 Crédits

- **Assets 3D** : Winch Gate Properties (Ryzom)
- **Textures HD+** : Ludo (upscale x2 via IA)
- **Conversion Godot** : Ludo (Xiom)
- **Outils** : Patina, Blender, Godot 4

## 📞 Contact

- **Site** : [xiom.be](https://xiom.be)

## 🔧 Configuration Godot

### Paramètres d'import recommandés
Pour les fichiers `.glb` :
- **Compression** : Désactivée (pour les tests)
- **Normales** : Importées (pas de recalcul)
- **Échelle** : 1.0 (ajustée lors de l'export depuis Patina)
- **Rotation** : Y-Up (Godot standard)

### Plugins utiles
- **GLTF 2.0** : Déjà inclus dans Godot 4
- **Animation** : Pour gérer les animations complexes

## ⚠️ Problèmes connus

| Problème | Solution |
|----------|----------|
| Modèle trop grand | Appliquer un scale factor de 0.01 dans Patina avant export |
| Couleurs incorrectes | Vérifier que les textures sont bien embeddées dans le .glb |
| Animations manquantes | Exporter avec l'option "Export Animations" dans Patina |
| Rotation bizarre | Appliquer une rotation X -90° dans Godot |
| Collisions absentes | Ajouter manuellement un `CollisionShape3D` |

## 📝 Notes

- La musique de Ryzom **n'est pas incluse** (non libérée)
- Les fichiers convertis doivent **conserver la même licence** (CC-BY-SA)
- Le nom "Ryzom 2" **n'est pas autorisé** (utiliser "Ryzom Godot" ou similaire)
