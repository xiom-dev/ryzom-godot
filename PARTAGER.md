# Démonstration Silan — Ryzom Godot

Prototype de Xiom. La carte native est explorable à pied, à la nage et sur
le dragon. Le camp reste incomplet ; les PNJ, les missions et les populations
natives de Silan ne sont pas encore intégrés. L'avatar, la monture et l'inventaire
viennent du prototype. Le premier chargement peut prendre un moment.

Base du 18 novembre 2026 (voir `base.txt` à côté de l'exécutable pour la
date exacte de la base qui accompagne ce ZIP). Des essais du banc d'essai
sont publiés séparément : on pose le dernier `.pck` téléchargé dans le dossier
`essais/` à côté de l'exécutable, puis on relance ; un essai fait pour une
autre base est ignoré au démarrage.

## Pour jouer

Extraire tout le ZIP dans un dossier. Godot et Ryzom ne sont pas à installer.
Les versions proposées sont pour PC x86_64, avec une carte graphique et un
pilote compatibles avec le rendu Forward+ de Godot (Vulkan).

- Windows : lancer `Silan.exe`, en conservant `Silan.pck` dans le même dossier.
- Linux : lancer `Silan.x86_64`. Au besoin, dans le dossier extrait :

  ```sh
  chmod +x Silan.x86_64
  ./Silan.x86_64
  ```

ZQSD (AZERTY), WASD (QWERTY) ou flèches pour se déplacer ; Verr. Maj
active ou désactive la marche ; Maj pour courir en mode petit trot ; Espace pour sauter ; clic droit pour
regarder ; I pour l'inventaire.
F appelle le dragon et permet de monter ; Espace décolle ou atterrit ;
C ou Ctrl descend en vol ; F permet de descendre de la monture au sol.
F2 passe en vue aérienne et revient au personnage ; R recentre la vue
aérienne sur le camp ; F6 compare les reflets du décor et du zoraï d'essai ;
F7 compare les lightmaps du village.
F8 compare les textures du décor et du sol d'origine et le profil HD/créatif préparé.
F9 compare le rendu détaillé du sol au rendu simplifié précédent.
F11 active l'essai du personnage zoraï et range l'arme tenue automatiquement.
Un second F11 revient au prototype et remet l'arme précédente si elle est
toujours possédée et qu'aucune autre arme n'a été choisie. Les actions dont les
animations restent à porter utilisent temporairement l'avatar du prototype.
Le zoraï garde son apparence pendant le saut et l'atterrissage, avec une
animation adaptée de poses natives d'entrée dans l'eau.
Il garde aussi son apparence à la nage : repos, nage avant, rapide avec Maj
et nage arrière utilisent quatre clips natifs. La flottaison, les vitesses
et la plongée restent celles du prototype.
Il utilise aussi les pas de côté et la marche arrière natifs. Le recul est
limité à la vitesse de marche native (1,62 m/s), même avec Maj.
F5 sauvegarde position, caméra, inventaire, équipement, coquilles et compétences
du prototype ; Maj + F5 reprend cet état. Un seul fichier est conservé entre
les sessions dans les données Godot. Les anciens repères conservent leur fonction
de retour à l'emplacement. Missions et objets temporaires du monde restent à porter.
F3 affiche les mesures de performances ; F10 ajoute ou retire quelques
Yubos d'essai près du joueur, à des positions provisoires. Ils ne sont
pas la population native de Silan et sont absents au démarrage normal.
Clic sur un Yubo ou Tab / Maj + Tab : sélectionner ; Échap : quitter la cible.
La fiche indique sa distance et son activité.
Près d'un Yubo au repos (moins de 2 m), il peut se tourner vers vous et
jouer un aboiement animé sans son. S'éloigner de 4 m réarme cette réaction d'essai.
4 lance la prospection du prototype, E extrait.

Pour signaler un problème : joindre une capture, le système utilisé, la carte
graphique et l'endroit où il se produit. Cette version ne se connecte pas au
serveur Ryzom.

## Pour fabriquer les paquets (développeur)

Dans le projet, avec Python 3, curl et Godot Flatpak 4.7.2 :

```sh
cd /home/ludo/jeu/ryzom/ryzom-godot
python3 outils/exporter_demo.py --installer-modeles
```

La première fois, cette commande télécharge les modèles d'export officiels
(environ 1,2 Go), vérifie leur SHA-256, installe les versions Windows/Linux,
importe le projet, produit les exécutables et vérifie leurs données hors du
dossier source. Elle crée dans `export/` : `Silan-windows.zip`,
`Silan-linux.zip` et `Silan-sources.zip`. Ensuite, sans téléchargement :

```sh
python3 outils/exporter_demo.py
```

Pour reconstruire les trois archives puis mettre à jour la date et les
tailles des téléchargements dans `page.html`, depuis n'importe quel dossier :

```sh
python3 /home/ludo/jeu/ryzom/ryzom-godot/outils/construire_demo.py
```

La page n'est modifiée qu'après la réussite de l'exporteur. Les trois ZIP
et `page.html` sont alors à verser depuis le dossier local du site indiqué
à la fin du script.

Pour construire à part, en conservant les archives précédentes :

```sh
python3 outils/exporter_demo.py --sortie export/nouvelle-demo
```

L'exporteur contrôle aussi le démarrage du véritable exécutable Linux,
jusqu'à la fabrication du sol HD puis pendant 120 images stables. Ce test
détecte les fonctions absentes des modèles d'export que l'éditeur seul
ne permet pas de vérifier. Il utilise l'argument utilisateur
`-- --verifier-demarrage-export` : les modèles officiels n'acceptent pas
`--path` ou `--script`. Le rendu graphique et le lancement sur Windows
restent à contrôler sur les machines des testeurs.

Une fois les vérifications et les trois ZIP terminés, l'exporteur les copie
automatiquement dans `/home/ludo/jeu/ryzom/xiom-dev/site-domaine/ryzom-godot/`,
sous les noms `Silan-linux.zip`, `Silan-windows.zip` et `Silan-sources.zip`.
Les copies sont contrôlées par SHA-256 avant de remplacer celles du site.
Les fichiers liés aux anciennes archives ne sont pas modifiés en place.
Les constructions précédentes restent dans leurs dossiers d'export horodatés.
Les modes `--preparer` et `--verifier-paquet` ne copient aucune archive.

Si les exécutables existent déjà et que seule la vérification ou la création
des ZIP a été interrompue, reprendre sans refaire l'export :

```sh
python3 outils/exporter_demo.py --emballer-existants
```

Partager le ZIP Windows ou Linux avec `Silan-sources.zip`, qui contient le
projet modifiable et le code correspondant (AGPL v3). Les sources converties
sont incluses : aucune extraction du client Ryzom n'est nécessaire pour
réimporter le projet dans Godot. Les outils de conversion d'origine peuvent
avoir des dépendances supplémentaires décrites dans `SILAN.md`.

Un lien de téléchargement peut pointer vers ces archives sur l'hébergement
de votre choix. Il faut télécharger et extraire le jeu pour le lancer.

Crédits et licences : voir `CREDITS.md`, `LICENSE` et `Godot-licences.txt`.
Les données graphiques Ryzom sont de Nevrax / Winch Gate Properties Ltd.,
sous CC BY-SA 3.0. L'archive des sources ne contient pas le client Ryzom ni
ses archives BNP, ni les conversations de développement.
