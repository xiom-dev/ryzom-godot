# Placement de la tour de garde — référence publique

`botobjects_newbieland.primitive` est une copie inchangée de :

https://github.com/ryzom/ryzomcore_leveldesign/blob/6d84700b91113a7d2147e2c738f41de19b052ad7/primitives/newbieland/botobjects_newbieland.primitive

Branche consultée : `core4`, commit `6d84700b91113a7d2147e2c738f41de19b052ad7`.
Le dépôt de référence annonce une double licence CC BY-SA 3.0 / FAL 1.3 ;
ce projet réutilise ces données sous CC BY-SA 3.0. Crédit : Winch Gate
Properties Ltd. / contributeurs Ryzom Core.

Ce fichier place un seul objet : `object_watch_tower`, en coordonnées NeL
`(10302.816406, -11711.168945, 0)`, angle `-7.677267` radians.
Le client actuel résout cette fiche vers `ge_mission_tourgarde.shape`,
échelle 1, non traversable. L'empreinte de la primitive est conservée
dans chaque placement importé.

L'altitude zéro du point est interprétée explicitement avec `--altitudes si-zero` :
la position X/Y et la rotation viennent de la primitive, tandis que la hauteur
est déterminée sur le terrain natif importé. Ce choix est enregistré dans le JSON.
La comparaison visuelle avec le camp du client actuel reste à faire.

Les huit primitives publiques de Newbieland examinées ne contiennent aucun
placement des tentes préparées. Elles décrivent une version de référence
partielle et ne suffisent pas à reconstruire tout le camp actuel.
Le point `object_karavan_device_neutrl_sel` du fichier `ring_entry_newbieland`
correspond à `ge_mission_ringate_teleport.ps` ; il reste exclu de l'import statique.
