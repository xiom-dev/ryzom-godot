#!/usr/bin/env python3
"""Fabrique les ZIP autonomes Windows/Linux et le projet source correspondant.

Python standard uniquement. Par defaut, utilise le Godot Flatpak installe.
Les operations longues sont executees par l'utilisateur dans son terminal.
"""
import argparse
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parent / "silan"))
import pck

PROJET = Path(__file__).resolve().parents[1]
SORTIE = PROJET / "export"
DESTINATION_ARCHIVES = Path("/home/ludo/jeu/ryzom/xiom-dev/site-domaine/ryzom-godot")
VERSION = "4.7.2"

# Fichiers propres a ce PC : jamais dans un .pck, un ZIP ou un texte livre.
# La liste est dans outils/exclusions_privees.json, lui-meme jamais publie ;
# sans ce fichier, l'export s'arrete.
EXCLUSIONS = PROJET / "outils/exclusions_privees.json"
if not EXCLUSIONS.is_file():
    raise SystemExit(f"Liste des exclusions absente : {EXCLUSIONS}")
_PRIVE = json.loads(EXCLUSIONS.read_text(encoding="utf-8"))
CHEMINS_PRIVES = _PRIVE["chemins"]
TEXTES_INTERDITS = _PRIVE["textes"]


def chemin_prive(relatif):
    """Vrai si le chemin relatif tombe dans la liste privee."""
    return any(relatif == c.rstrip("/") or relatif.startswith(c) for c in CHEMINS_PRIVES)


def textes_interdits():
    """Textes interdits, plus les noms des fichiers du dossier prive, lus a
    chaque export (jamais recopies en dur), sauf le nom permis."""
    textes = list(TEXTES_INTERDITS)
    dossier = PROJET / _PRIVE["dossier_noms"]
    if dossier.is_dir():
        for f in sorted(dossier.iterdir()):
            if f.is_file() and f.name != _PRIVE["permis"]:
                textes.append(f.name)
    return textes


def verifier_rien_de_prive(noms, lire):
    """Garde-fou obligatoire, appele sur chaque archive et chaque .pck avant
    toute copie vers le site. noms : noms de fichiers (dans un .pck : sans
    res://, et les .tscn deviennent .tscn.remap) ; lire(nom) -> octets.
    Refuse si un nom commence par un chemin prive ou le contient, ou si un
    fichier contient l'un des textes interdits (octets, toutes extensions).
    En cas de refus : SystemExit avec le nom fautif, et rien n'est copie."""
    octets_interdits = [t.encode("utf-8") for t in textes_interdits()]
    for nom in noms:
        normalise = nom.removeprefix("res://")
        if normalise.endswith(".tscn"):
            normalise += ".remap"
        for c in CHEMINS_PRIVES:
            if normalise.startswith(c) or c in normalise:
                raise SystemExit(f"REFUS : chemin prive dans l'archive : {nom}")
    for nom in noms:
        donnees = lire(nom)
        for octets in octets_interdits:
            if octets in donnees:
                raise SystemExit(
                    f"REFUS : texte prive dans {nom} : {octets.decode('utf-8', 'replace')}")


def verifier_archive(chemin):
    """Garde-fou sur un fichier produit : .pck directement, .zip en listant
    aussi le .pck embarque (recursion)."""
    chemin = Path(chemin)
    if chemin.suffix == ".pck":
        verifier_rien_de_prive([e["chemin"] for e in pck.lister(chemin)],
                               lambda n: pck.lire(chemin, n))
        return
    # Extraction dans export/ : /tmp est en memoire vive sous Debian.
    SORTIE.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(chemin) as z, tempfile.TemporaryDirectory(dir=SORTIE) as tmp:
        noms, lecteurs = [], {}
        for m in z.infolist():
            if m.filename.endswith(".pck"):
                temporaire = Path(tmp) / Path(m.filename).name
                temporaire.write_bytes(z.read(m))
                for e in pck.lister(temporaire):
                    noms.append(e["chemin"])
                    lecteurs[e["chemin"]] = (lambda t: lambda n: pck.lire(t, n))(temporaire)
            else:
                noms.append(m.filename)
                lecteurs[m.filename] = (lambda zz, mm: lambda n: zz.read(mm))(z, m)
        verifier_rien_de_prive(noms, lambda n: lecteurs[n](n))
MODELES_URL = ("https://github.com/godotengine/godot-builds/releases/download/"
               "4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz")
MODELES_SHA256 = "f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011"


def executer(godot, *arguments):
    subprocess.run([*godot, "--headless", "--path", str(PROJET), *arguments],
                   cwd=PROJET, check=True)


def installer_modeles():
    cible = (Path.home() / ".var/app/org.godotengine.Godot/data/godot/"
             "export_templates/4.7.2.stable")
    archive = SORTIE / "cache" / "Godot_v4.7.2-stable_export_templates.tpz"
    archive.parent.mkdir(parents=True, exist_ok=True)
    if not archive.exists():
        temporaire = archive.with_suffix(".part")
        print("Telechargement officiel : environ 1,2 Go (une seule fois).", flush=True)
        subprocess.run(["curl", "--fail", "--location", "--retry", "3",
                        "--output", str(temporaire), MODELES_URL], check=True)
        temporaire.replace(archive)
    with archive.open("rb") as flux:
        empreinte = hashlib.file_digest(flux, "sha256").hexdigest()
    if empreinte != MODELES_SHA256:
        raise SystemExit(f"Archive incorrecte : supprimer {archive}, puis relancer.")
    cible.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as z:
        # N'installer que les deux cibles de cette demo.
        for nom in ("linux_release.x86_64", "windows_release_x86_64.exe", "version.txt"):
            with z.open("templates/" + nom) as src, (cible / nom).open("wb") as dst:
                shutil.copyfileobj(src, dst)
            if nom.startswith("linux_"):
                (cible / nom).chmod(0o755)
    print("Modeles Windows/Linux installes dans", cible, flush=True)


def ressources():
    fichiers = []
    extensions = {".gd", ".gdshader", ".gdshaderinc", ".tres", ".tscn",
                  ".png", ".jpg", ".wav", ".glb", ".gltf"}
    for dossier in ("scripts", "shaders", "scenes", "materiaux", "textures", "sons", "modeles/silan"):
        for f in (PROJET / dossier).rglob("*"):
            relatif = f.relative_to(PROJET).as_posix()
            if (f.is_file() and f.suffix in extensions
                    and not relatif.startswith("textures/dragon/")
                    and relatif != "materiaux/dragon.tres"
                    and relatif != "scenes/monde.tscn"
                    and not chemin_prive(relatif)):
                fichiers.append(relatif)
    # Les anciens essais de conversion Ryzom a la racine de modeles/ ne sont
    # pas utilises par Silan. Le dragon noir reste egalement hors des paquets.
    for f in (PROJET / "modeles").iterdir():
        if ((f.suffix == ".glb" and f.name != "dragon.glb")
                or f.name in {"personnage.gltf", "dragon_glace.gltf"}):
            relatif = f.relative_to(PROJET).as_posix()
            if not chemin_prive(relatif):
                fichiers.append(relatif)
    for dossier in ("modeles/personnage", "modeles/dragon_glace"):
        fichiers.extend(f.relative_to(PROJET).as_posix()
                        for f in (PROJET / dossier).iterdir() if f.suffix == ".png")
    return sorted(set(fichiers))


def preparer():
    manifeste = json.loads((PROJET / "donnees/silan/eclairage_village.json").read_text())
    source = PROJET / manifeste["source_gltf"].removeprefix("res://")
    if hashlib.sha256(source.read_bytes()).hexdigest() != manifeste["sha256_gltf"]:
        raise SystemExit("Lightmaps obsoletes : python3 outils/preparer_lightmaps_village.py")
    sol_path = PROJET / "donnees/silan/sol_detail.json"
    if sol_path.exists():
        sol = json.loads(sol_path.read_text())
        for cle, empreinte in (("terrain", "sha256_terrain"), ("binaire", "sha256_binaire")):
            fichier = PROJET / sol[cle].removeprefix("res://")
            if hashlib.sha256(fichier.read_bytes()).hexdigest() != sol[empreinte]:
                raise SystemExit("Sol detaille obsolete : python3 outils/preparer_sol_detail_silan.py --convertir")
    for reflets_path in (PROJET / "donnees/silan/reflets_camp.json", PROJET / "donnees/silan/reflets_village.json"):
        if not reflets_path.exists():
            continue
        reflets = json.loads(reflets_path.read_text())
        for chemin, modele in reflets["modeles"].items():
            source = PROJET / chemin.removeprefix("res://")
            if hashlib.sha256(source.read_bytes()).hexdigest() != modele["sha256_gltf"]:
                lot = "village" if reflets_path.stem.endswith("village") else "camp"
                raise SystemExit(f"Reflets obsoletes : python3 outils/preparer_reflets_{lot}_silan.py --convertir")
    collisions_path = PROJET / "donnees/silan/collisions_vegetation.json"
    if collisions_path.exists():
        collisions = json.loads(collisions_path.read_text())
        source = PROJET / collisions["source_monde"].removeprefix("res://")
        if hashlib.sha256(source.read_bytes()).hexdigest() != collisions["sha256_monde"]:
            raise SystemExit("Collisions vegetales obsoletes : python3 outils/preparer_collisions_vegetation_silan.py --convertir")
    monde = json.loads((PROJET / "donnees/silan/monde.json").read_text())
    for description in monde["modeles"].values():
        if description.get("etat") == "converti":
            fichier = PROJET / description["scene"].removeprefix("res://")
            if not fichier.is_file():
                raise SystemExit(f"Modele absent : {fichier}")
    fiches = list((PROJET / "donnees/silan/creatures").glob("*.json"))
    personnage = PROJET / "donnees/silan/personnage_reference.json"
    if personnage.exists():
        fiches.append(personnage)
    for chemin in fiches:
        creature = json.loads(chemin.read_text())
        dossier = (PROJET / creature["scene"].removeprefix("res://")).parent
        for nom, source in creature["fichiers"].items():
            fichier = dossier / nom
            if not fichier.is_file() or hashlib.sha256(fichier.read_bytes()).hexdigest() != source["sha256"]:
                outil = "importer_personnage_silan" if chemin == personnage else "importer_creature_silan"
                raise SystemExit(f"Acteur obsolete : {fichier} ; python3 outils/{outil}.py --convertir")
    complements = json.loads((PROJET / "donnees/silan/animations_yubo.json").read_text())
    base = PROJET / complements["modele_base"].removeprefix("res://")
    if hashlib.sha256(base.read_bytes()).hexdigest() != complements["sha256_modele_base"]:
        raise SystemExit("Base du complement Yubo obsolete : python3 outils/preparer_animations_yubo_silan.py --convertir")
    dossier = (PROJET / complements["scene"].removeprefix("res://")).parent
    for nom, source in complements["fichiers"].items():
        fichier = dossier / nom
        if not fichier.is_file() or hashlib.sha256(fichier.read_bytes()).hexdigest() != source["sha256"]:
            raise SystemExit(f"Animations Yubo obsoletes : {fichier} ; python3 outils/preparer_animations_yubo_silan.py --convertir")
    selection = ressources()
    blocs = []
    for i, (nom, plateforme, fichier) in enumerate([
            ("Silan Linux", "Linux", "linux/Silan.x86_64"),
            ("Silan Windows", "Windows Desktop", "windows/Silan.exe")]):
        blocs.append(f'''[preset.{i}]
name={json.dumps(nom)}
platform={json.dumps(plateforme)}
runnable=true
custom_features="silan_export"
export_filter="resources"
export_files=PackedStringArray({", ".join(json.dumps("res://" + p, ensure_ascii=False) for p in selection)})
include_filter="donnees/silan/*.json,donnees/silan/creatures/*.json"
exclude_filter={json.dumps(",".join(c for c in CHEMINS_PRIVES if c.startswith(("donnees/", "modeles/", "scenes/", "scripts/"))))}
export_path="export/{fichier}"
script_export_mode=0

[preset.{i}.options]
binary_format/architecture="x86_64"
binary_format/embed_pck=false
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
debug/export_console_wrapper=0
codesign/enable=false
application/modify_resources=false
''')
    (PROJET / "export_presets.cfg").write_text("\n".join(blocs), encoding="utf-8")
    print(f"Presets prets : {len(selection)} ressources + donnees JSON.", flush=True)
    return selection


def archive_sources(selection):
    fichiers = {"project.godot", "export_presets.cfg", "README.md",
                "PARTAGER.md", "CREDITS.md", "LICENSE", "modeles/SOURCES.md", "textures/SOURCES.md"}
    for dossier in ("scripts", "shaders", "scenes", "materiaux", "textures", "sons",
                    "modeles/silan", "modeles/personnage", "modeles/dragon_glace", "outils"):
        fichiers.update(f.relative_to(PROJET).as_posix()
                        for f in (PROJET / dossier).rglob("*")
                        if f.is_file() and "__pycache__" not in f.parts
                        and not chemin_prive(f.relative_to(PROJET).as_posix()))
    for relatif in selection:
        f = PROJET / relatif
        if chemin_prive(relatif):
            continue
        fichiers.add(relatif)
        if f.suffix == ".gltf":
            document = json.loads(f.read_text())
            for section in ("buffers", "images"):
                for objet in document.get(section, []):
                    uri = objet.get("uri", "")
                    if uri and not uri.startswith("data:"):
                        fichiers.add((f.parent / uri).relative_to(PROJET).as_posix())
        for suffixe in (".import", ".uid"):
            if (PROJET / (relatif + suffixe)).is_file():
                fichiers.add(relatif + suffixe)
    fichiers.update(f.relative_to(PROJET).as_posix() for f in (PROJET / "donnees/silan").rglob("*.json")
                    if not chemin_prive(f.relative_to(PROJET).as_posix()))
    fichiers.update(f.relative_to(PROJET).as_posix()
                    for f in (PROJET / "donnees/silan/sources_reference").rglob("*") if f.is_file())
    # Scripts Blender disponibles, sans les fichiers sources volumineux externes.
    fichiers.update(f.relative_to(PROJET).as_posix() for f in (PROJET / "blender").glob("*.py"))
    chemin = SORTIE / "Silan-sources.zip"
    with zipfile.ZipFile(chemin, "w", zipfile.ZIP_DEFLATED, compresslevel=3) as z:
        for relatif in sorted(fichiers):
            if (relatif.startswith("textures/dragon/") or relatif == "materiaux/dragon.tres"
                    or relatif.endswith(".pyc") or chemin_prive(relatif)):
                continue
            z.write(PROJET / relatif, "Silan-sources/" + relatif)
    return chemin


def archive_code():
    """Silan-code.zip : le code seul, relu et refait a chaque essai (~1 Mo)."""
    fichiers = {"project.godot", "README.md", "PARTAGER.md", "CREDITS.md", "LICENSE",
                "BANC-ESSAI.md", "essai.sh"}
    for dossier in ("scripts", "shaders", "outils"):
        fichiers.update(f.relative_to(PROJET).as_posix()
                        for f in (PROJET / dossier).rglob("*")
                        if f.is_file() and "__pycache__" not in f.parts
                        and not chemin_prive(f.relative_to(PROJET).as_posix()))
    fichiers.update(f.relative_to(PROJET).as_posix()
                    for f in (PROJET / "scenes").glob("*.tscn")
                    if not chemin_prive(f.relative_to(PROJET).as_posix()))
    fichiers.update(f.name for f in PROJET.glob("_capture_*.gd"))
    chemin = SORTIE / "Silan-code.zip"
    with zipfile.ZipFile(chemin, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for relatif in sorted(fichiers):
            z.write(PROJET / relatif, "Silan-code/" + relatif)
    return chemin


def nom_essai_valide(nom):
    """--essai : lettres minuscules, chiffres et tirets."""
    return re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", nom or "") is not None


def verifier_base(dossier):
    """La base d'export doit exister et son .pck correspondre a base.json."""
    dossier = Path(dossier)
    base_json = dossier / "base.json"
    paquet = dossier / "Silan.pck"
    if not base_json.is_file() or not paquet.is_file():
        raise SystemExit(f"Base absente : {dossier} (export complet d'abord)")
    attendu = json.loads(base_json.read_text())
    empreinte = hashlib.sha256(paquet.read_bytes()).hexdigest()
    if empreinte != attendu["sha256"]:
        raise SystemExit(f"Base {dossier} alteree : sha256 ne correspond plus a base.json")
    return attendu["identifiant"]


def copier_archives(archives, destination=DESTINATION_ARCHIVES):
    """Copier les ZIP termines, sans modifier les anciennes copies par lien dur.

    Preparer et verifier toutes les copies avant de remplacer les fichiers
    du site. Les constructions horodatees restent dans le dossier d'export.
    """
    destination = destination.expanduser().resolve()
    for archive in archives:
        if not archive.is_file():
            raise FileNotFoundError(f"Archive absente : {archive}")
    cibles = [destination / archive.name for archive in archives]
    if all(archive.resolve() == cible for archive, cible in zip(archives, cibles)):
        return cibles
    destination.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".silan-archives-", dir=destination) as temporaire:
        copies = []
        for archive in archives:
            copie = Path(temporaire) / archive.name
            shutil.copy2(archive, copie)
            with archive.open("rb") as original, copie.open("rb") as duplicata:
                if hashlib.file_digest(original, "sha256").digest() != hashlib.file_digest(duplicata, "sha256").digest():
                    raise OSError(f"Copie incorrecte : {archive}")
            copies.append(copie)
        for copie, cible in zip(copies, cibles):
            copie.replace(cible)
    return cibles


def installer_base(identifiant):
    """Apres un export complet reussi : la base courante devient export/base/
    (Silan.pck, Silan.x86_64, base.json, base.txt) ; la precedente est renommee
    export/base-<ancien identifiant>/, jamais effacee."""
    paquet = SORTIE / "linux/Silan.pck"
    base_dir = SORTIE / "base"
    if (base_dir / "base.json").is_file():
        ancien = json.loads((base_dir / "base.json").read_text())["identifiant"]
        cible = SORTIE / f"base-{ancien}"
        if cible.exists():
            raise SystemExit(f"Collision de base : {cible} existe deja, rien n'est efface")
        shutil.move(str(base_dir), str(cible))
    base_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(paquet, base_dir / "Silan.pck")
    shutil.copy2(SORTIE / "linux/Silan.x86_64", base_dir / "Silan.x86_64")
    empreinte = hashlib.sha256(paquet.read_bytes()).hexdigest()
    (base_dir / "base.json").write_text(json.dumps(
        {"identifiant": identifiant, "sha256": empreinte, "taille": paquet.stat().st_size},
        indent=1) + "\n", encoding="utf-8")
    (base_dir / "base.txt").write_text(identifiant + "\n", encoding="utf-8")
    print(f"Base installee : export/base/ ({identifiant})")


def exporter_essai(godot, nom, identifiant):
    """--essai NOM : petit .pck depuis la base, sans la reconstruire."""
    base_dir = SORTIE / "base"
    base = verifier_base(base_dir)
    essais_dir = SORTIE / "essais"
    essais_dir.mkdir(exist_ok=True)
    paquet = essais_dir / f"essai-{base}-{identifiant}-{nom}.pck"
    executer(godot, "--import")
    executer(godot, "--export-patch", "Silan Linux", str(paquet),
             "--patches", str((base_dir / "Silan.pck").resolve()))
    if any(e["chemin"] == ".godot/global_script_class_cache.cfg" for e in pck.lister(paquet)):
        raise SystemExit("Refus : l'essai ajoute une class_name "
                         "(.godot/global_script_class_cache.cfg) ; il faut une nouvelle base.")
    verifier_archive(paquet)
    # Controle avec liens durs vers la base (pas de copie de 700 Mo).
    verif = SORTIE / "verification-essai"
    if verif.exists():
        shutil.rmtree(verif)
    (verif / "essais").mkdir(parents=True)
    os.link(base_dir / "Silan.x86_64", verif / "Silan.x86_64")
    os.link(base_dir / "Silan.pck", verif / "Silan.pck")
    (verif / "base.txt").write_text(base + "\n", encoding="utf-8")
    os.link(paquet, verif / "essais" / paquet.name)
    controle = subprocess.run([str(verif / "Silan.x86_64"), "--headless", "--fixed-fps", "60",
                    "--log-file", str(SORTIE / "demarrage-essai.log"),
                    "--", "--verifier-demarrage-export"], cwd=verif,
                    capture_output=True, text=True, timeout=90)
    print(controle.stdout, end="", flush=True)
    print(controle.stderr, end="", flush=True)
    controle.check_returncode()
    if (f"ESSAI CHARGE : {paquet.name}" not in controle.stdout
            or "ESSAI DEMARRAGE EXPORT" not in controle.stdout
            or any(mot in controle.stdout + controle.stderr for mot in ["ERROR:", "SCRIPT ERROR:"])):
        raise SystemExit("Demarrage de l'essai non valide : voir demarrage-essai.log")
    code = archive_code()
    verifier_archive(code)
    for f in (paquet, code):
        print(f"{f} : {f.stat().st_size / 1024**2:.1f} Mio")
    for copie in copier_archives([paquet, code]):
        print(f"Archive pour le site : {copie} ({Path(copie).stat().st_size / 1024**2:.1f} Mio)")


def main():
    global SORTIE
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--godot", default="flatpak run org.godotengine.Godot")
    p.add_argument("--installer-modeles", action="store_true")
    p.add_argument("--preparer", action="store_true", help="Ecrire les presets sans lancer l'export")
    p.add_argument("--verifier-paquet", action="store_true", help="Exporter/tester un PCK sans modeles d'export")
    p.add_argument("--emballer-existants", action="store_true", help="Verifier et zipper les executables deja exportes, sans les reconstruire")
    p.add_argument("--essai", metavar="NOM", help="Petit .pck d'essai depuis la base (minuscules, chiffres, tirets)")
    p.add_argument("--sortie", type=Path, help="Construire dans un dossier separe (sans toucher aux anciennes archives)")
    args = p.parse_args()
    if args.essai and not nom_essai_valide(args.essai):
        p.error(f"Nom d'essai invalide : {args.essai!r} (lettres minuscules, chiffres, tirets)")
    if args.verifier_paquet and args.emballer_existants:
        p.error("Choisir --verifier-paquet ou --emballer-existants")
    if args.sortie:
        SORTIE = args.sortie.expanduser().resolve()
    SORTIE.mkdir(parents=True, exist_ok=True)
    if args.installer_modeles:
        installer_modeles()
    selection = preparer()
    if args.preparer:
        return
    godot = shlex.split(args.godot)
    version = subprocess.check_output([*godot, "--version"], text=True).strip()
    if not version.startswith(VERSION + ".stable"):
        raise SystemExit(f"Version attendue : {VERSION}.stable ; trouvee : {version}")
    identifiant = datetime.now().strftime("%Y%m%d-%H%M")
    if args.essai:
        exporter_essai(godot, args.essai, identifiant)
        return
    if not args.emballer_existants:
        executer(godot, "--import")
    if args.verifier_paquet:
        executer(godot, "--export-pack", "Silan Linux", str(SORTIE / "verification.pck"))
        paquets = [SORTIE / "verification.pck"]
    else:
        paquets = []
        for plateforme, nom, binaire in [("linux", "Silan Linux", "Silan.x86_64"),
                                           ("windows", "Silan Windows", "Silan.exe")]:
            dossier = SORTIE / plateforme
            dossier.mkdir(exist_ok=True)
            if not args.emballer_existants:
                for ancien in (dossier / binaire, dossier / "Silan.pck"):
                    ancien.unlink(missing_ok=True)
                executer(godot, "--export-release", nom, str(dossier / binaire))
            if not (dossier / binaire).is_file() or not (dossier / "Silan.pck").is_file():
                raise SystemExit(f"Export incomplet dans {dossier}")
            paquets.append(dossier / "Silan.pck")
    # Le controle tourne hors du projet : aucun repli vers les fichiers source.
    # Le /tmp de Flatpak est distinct de celui de Python sur l'hote.
    # Utiliser le dossier export/, accessible aux deux processus.
    with tempfile.TemporaryDirectory(prefix="verification-", dir=SORTIE) as temporaire:
        test = Path(temporaire) / "verifier.gd"
        shutil.copyfile(PROJET / "outils/tests/verifier_export_silan.gd", test)
        for paquet in paquets:
            subprocess.run([*godot, "--headless", "--path", temporaire, "--main-pack",
                            str(paquet), "--script", str(test), "--",
                            str(SORTIE / "Godot-licences.txt")], check=True, cwd=temporaire,
                           timeout=120)
        subprocess.run([*godot, "--headless", "--path", temporaire, "--main-pack",
                        str(paquets[0]), "--quit-after", "12"], check=True, cwd=temporaire,
                       timeout=120)
        # Demarrer au-dela de la fabrication progressive du sol et verifier
        # sa stabilite. Le compresseur de l'editeur masquait un echec release.
        if args.verifier_paquet:
            lancement = [*godot, "--main-pack", str(paquets[0])]
        else:
            lancement = [str(SORTIE / "linux/Silan.x86_64")]
        controle = subprocess.run([*lancement, "--headless", "--fixed-fps", "60",
                        "--log-file", str(SORTIE / "demarrage-linux.log"),
                        "--", "--verifier-demarrage-export"], cwd=paquets[0].parent,
                       capture_output=True, text=True, timeout=90)
        print(controle.stdout, end="", flush=True)
        print(controle.stderr, end="", flush=True)
        controle.check_returncode()
        if ("ESSAI DEMARRAGE EXPORT" not in controle.stdout or
                any(mot in controle.stdout + controle.stderr for mot in ["ERROR:", "SCRIPT ERROR:"])):
            raise SystemExit("Demarrage du paquet non valide : voir demarrage-linux.log")
    if args.verifier_paquet:
        verifier_archive(SORTIE / "verification.pck")
        print("Paquet de donnees valide. Executables non generes.")
        return
    # Garde-fou obligatoire avant toute copie vers le site.
    for paquet in paquets:
        verifier_archive(paquet)
    installer_base(identifiant)
    source = archive_sources(selection)
    code = archive_code()
    verifier_archive(source)
    verifier_archive(code)
    for plateforme in ("linux", "windows"):
        dossier = SORTIE / plateforme
        (dossier / "base.txt").write_text(identifiant + "\n", encoding="utf-8")
        for fichier in ("CREDITS.md", "LICENSE"):
            shutil.copyfile(PROJET / fichier, dossier / fichier)
        shutil.copyfile(PROJET / "PARTAGER.md", dossier / "LIRE-MOI.md")
        shutil.copyfile(SORTIE / "Godot-licences.txt", dossier / "Godot-licences.txt")
        with zipfile.ZipFile(SORTIE / f"Silan-{plateforme}.zip", "w", zipfile.ZIP_DEFLATED, compresslevel=3) as z:
            for f in sorted(dossier.iterdir()):
                if f.is_file() and f.name in {"Silan.exe", "Silan.x86_64", "Silan.pck", "CREDITS.md", "LICENSE", "LIRE-MOI.md", "Godot-licences.txt", "base.txt"}:
                    z.write(f, f"Silan-{plateforme}/" + f.name)
    archives = [SORTIE / "Silan-linux.zip", SORTIE / "Silan-windows.zip", source, code]
    for a in archives:
        verifier_archive(a)
    for f in archives:
        print(f"{f} : {f.stat().st_size / 1024**2:.1f} Mio")
    for copie in copier_archives(archives):
        print(f"Archive pour le site : {copie} ({Path(copie).stat().st_size / 1024**2:.1f} Mio)")
    print("Partager le ZIP de la plateforme, accompagne de Silan-sources.zip et Silan-code.zip.")


if __name__ == "__main__":
    main()
