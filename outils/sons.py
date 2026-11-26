#!/usr/bin/env python3
# Fabrique les sons d'ambiance de la demo dans sons/*.wav, sans aucun
# enregistrement : tout est calcule ici (bruits filtres, sifflements), un peu
# comme une feuille de style qui dessine des degrades au lieu de poser des
# images. Rien d'emprunte : les sons sont des creations de la demo.
#
#   python3 /home/ludo/jeu/ryzom/ryzom-godot/outils/sons.py
#
# Les boucles (vent, ressac, pluie, grillons, fond sous l'eau) sont
# fabriquees "en cercle" : chaque bruit est filtre d'un seul bloc par
# transformee de Fourier (le debut et la fin se raccordent d'eux-memes), et
# chaque evenement (vague, goutte, chant) qui deborde de la fin reprend au
# debut. La boucle n'a donc aucune couture a l'oreille.
# Les oiseaux sont des chants courts, joues de temps en temps dans les arbres
# par scripts/ambiance.gd ; les coups d'aile du dragon, par scripts/oiseau.gd.

import os
import wave

import numpy as np

TAUX = 22050                       # echantillons par seconde (assez pour l'ambiance)
ICI = os.path.dirname(os.path.abspath(__file__))
SONS = os.path.normpath(os.path.join(ICI, "..", "sons"))
hasard = np.random.default_rng(2611)


# --- Briques ---------------------------------------------------------------

def bruit(duree):
    return hasard.standard_normal(int(duree * TAUX))


def bande(x, f1, f2, pente=0.0, douceur=0.15):
    # Garde les frequences entre f1 et f2 (bords adoucis), d'un seul bloc :
    # le resultat boucle sans couture. pente > 0 : les aigus de la bande
    # moins forts que les graves (bruit "rose", plus naturel).
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / TAUX)
    f = np.maximum(f, 1.0)
    m = 1.0 / (1.0 + np.exp(-(np.log(f) - np.log(f1)) / douceur))
    m *= 1.0 / (1.0 + np.exp((np.log(f) - np.log(f2)) / douceur))
    if pente:
        m *= (f1 / f) ** pente
    y = np.fft.irfft(X * m, len(x))
    return y / (np.std(y) + 1e-12)


def lfo(n, termes, graine, lent=1):
    # Ondulation lente entre 0 et 1, periodique sur toute la boucle (des
    # sinus qui font un nombre entier de tours) : rafales, houle.
    g = np.random.default_rng(graine)
    t = np.arange(n) / n
    v = np.zeros(n)
    for k in range(lent, lent + termes):
        v += g.uniform(0.4, 1.0) / k * np.sin(2 * np.pi * k * t + g.uniform(0, 2 * np.pi))
    return (v - v.min()) / (v.max() - v.min())


def poser(fond, evenement, debut):
    # Ajoute un evenement a la boucle a partir de l'echantillon "debut" ; ce
    # qui deborde de la fin repart au debut.
    n = len(fond)
    i = (int(debut) + np.arange(len(evenement))) % n
    np.add.at(fond, i, evenement)


def sifflement(frequences, duree, vibrato=(0.0, 0.0), harmonique=0.15, attaque=0.012, relache=0.05):
    # Une note sifflee : la frequence suit "frequences" (liste de points,
    # interpoles), avec un vibrato et un peu d'harmonique 2.
    n = int(duree * TAUX)
    t = np.arange(n) / TAUX
    pts = np.linspace(0.0, duree, len(frequences))
    f = np.interp(t, pts, frequences)
    if vibrato[0]:
        f = f + vibrato[1] * np.sin(2 * np.pi * vibrato[0] * t)
    phase = 2 * np.pi * np.cumsum(f) / TAUX
    y = np.sin(phase) + harmonique * np.sin(2 * phase)
    env = np.minimum(1.0, np.minimum(t / attaque, (duree - t) / relache))
    return y * np.clip(env, 0.0, 1.0) ** 1.5


def silence(duree):
    return np.zeros(int(duree * TAUX))


def ecrire(nom, x, crete):
    x = x - np.mean(x)
    x = x / (np.max(np.abs(x)) + 1e-12) * crete
    os.makedirs(SONS, exist_ok=True)
    chemin = os.path.join(SONS, nom + ".wav")
    with wave.open(chemin, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(TAUX)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    # Releve pour verifier sans ecouter : duree, niveau, brillance, couture.
    rms = np.sqrt(np.mean(x ** 2))
    spectre = np.abs(np.fft.rfft(x))
    f = np.fft.rfftfreq(len(x), 1.0 / TAUX)
    centre = np.sum(f * spectre) / np.sum(spectre)
    couture = abs(x[-1] - x[0]) / (np.mean(np.abs(np.diff(x))) + 1e-12)
    print("SONS %-10s %5.1f s  niveau %6.1f dB  crete %5.1f dB  centre %5d Hz  couture %.1f"
          % (nom, len(x) / TAUX, 20 * np.log10(rms), 20 * np.log10(np.max(np.abs(x))), centre, couture))


# --- Boucles ---------------------------------------------------------------

def vent():
    # Trois souffles (grave, medium, aigu) et un sifflement etroit, dont la
    # force suit des rafales lentes : la "couleur" du vent change avec elles.
    d = 16.0
    n = int(d * TAUX)
    rafale = lfo(n, 4, 11)
    rafale2 = lfo(n, 3, 12, lent=2)
    grave = bande(bruit(d), 50, 380, pente=0.6) * (0.3 + 0.7 * rafale)
    medium = bande(bruit(d), 280, 1200, pente=0.8) * (0.1 + 0.9 * rafale ** 1.6)
    aigu = bande(bruit(d), 1100, 3200, pente=1.0) * 0.35 * rafale ** 2.5
    sifflet = bande(bruit(d), 610, 680, douceur=0.03) * 0.3 * (rafale * rafale2) ** 2
    return grave + 0.7 * medium + aigu + sifflet


def ressac():
    # Trois vagues qui se brisent sur la greve : la masse d'eau monte
    # (grave), deferle (medium), puis l'ecume se retire en chuintant (aigu).
    d = 19.0
    n = int(d * TAUX)
    x = 0.12 * bande(bruit(d), 40, 400, pente=0.5)        # l'eau calme, toujours la
    g_grave = bande(bruit(d), 40, 350, pente=0.5)
    g_medium = bande(bruit(d), 300, 2400, pente=0.7)
    g_ecume = bande(bruit(d), 1800, 8000, pente=0.6)
    petillement = lfo(n, 40, 31, lent=60)                 # bulles d'ecume, rapides
    for t0, force in [(0.0, 1.0), (6.6, 0.8), (12.5, 0.92)]:
        u = np.arange(int(6.5 * TAUX)) / TAUX
        monte = np.clip(u / 1.8, 0, 1) ** 2 * np.exp(-np.clip(u - 2.2, 0, None) / 1.6)
        deferle = np.where(u < 1.6, 0.0, np.clip((u - 1.6) / 0.25, 0, 1) * np.exp(-np.clip(u - 1.85, 0, None) / 0.9))
        ecume = np.where(u < 1.9, 0.0, np.clip((u - 1.9) / 0.4, 0, 1) * np.exp(-np.clip(u - 2.3, 0, None) / 2.0))
        i = (int(t0 * TAUX) + np.arange(len(u))) % n
        poser(x, force * (0.8 * monte * g_grave[i] + 0.9 * deferle * g_medium[i]
                          + 0.55 * ecume * g_ecume[i] * (0.6 + 0.4 * petillement[i])), t0 * TAUX)
    return x


def pluie():
    # Un rideau de fines gouttes (bruit aigu) et des gouttes distinctes sur
    # les feuilles et le sol.
    d = 8.0
    n = int(d * TAUX)
    x = 0.5 * bande(bruit(d), 900, 9000, pente=0.4) * (0.85 + 0.15 * lfo(n, 3, 41))
    for _ in range(int(55 * d)):                          # petites gouttes claires
        f = hasard.uniform(1800, 5200)
        tau = hasard.uniform(0.002, 0.006)
        u = np.arange(int(tau * 6 * TAUX)) / TAUX
        a = hasard.exponential(0.35)
        poser(x, a * np.sin(2 * np.pi * f * u) * np.exp(-u / tau), hasard.uniform(0, n))
    for _ in range(int(6 * d)):                           # grosses gouttes sur les feuilles
        f = hasard.uniform(500, 1100)
        u = np.arange(int(0.08 * TAUX)) / TAUX
        f_u = f * (1 + 0.6 * u / 0.08)
        poser(x, 0.6 * np.sin(2 * np.pi * np.cumsum(f_u) / TAUX) * np.exp(-u / 0.014), hasard.uniform(0, n))
    return x


def grillons():
    # Trois grillons proches et un choeur lointain : des trains de 3 a 4
    # impulsions vers 4,5 kHz, repris a leur rythme propre.
    d = 7.5
    n = int(d * TAUX)
    x = np.zeros(n)
    for f, periode, force, nombre in [(4420, 0.62, 1.0, 3), (4810, 0.71, 0.8, 4), (5230, 0.55, 0.65, 3),
                                      (4600, 0.37, 0.25, 2), (5000, 0.43, 0.2, 2)]:
        impulsion = int(0.014 * TAUX)
        u = np.arange(impulsion) / TAUX
        env = np.sin(np.pi * u / 0.014) ** 2
        t = hasard.uniform(0, periode)
        while t < d:
            for k in range(nombre):
                debut = (t + k * 0.03) * TAUX
                poser(x, force * env * np.sin(2 * np.pi * f * (1 + hasard.uniform(-0.004, 0.004)) * u), debut)
            t += periode * hasard.uniform(0.92, 1.08)
    return x


def fond_eau():
    # Sous l'eau : un grondement sourd qui ondule, et des bulles qui montent.
    d = 10.0
    n = int(d * TAUX)
    x = bande(bruit(d), 20, 260, pente=0.8) * (0.7 + 0.3 * lfo(n, 4, 51))
    for _ in range(int(3.5 * d)):
        f0 = hasard.uniform(280, 900)
        duree = hasard.uniform(0.025, 0.06)
        u = np.arange(int(duree * TAUX)) / TAUX
        f = f0 * (1 + 0.7 * u / duree)
        bulle = np.sin(2 * np.pi * np.cumsum(f) / TAUX) * np.sin(np.pi * u / duree)
        poser(x, hasard.uniform(0.15, 0.5) * bulle, hasard.uniform(0, n))
    return x


# --- Oiseaux (chants courts) -----------------------------------------------

def oiseau_1():
    # Deux sifflements qui descendent, le second plus bas.
    return np.concatenate([
        sifflement([3300, 3150, 2500], 0.26, vibrato=(28, 45)), silence(0.07),
        sifflement([2950, 2800, 2150], 0.32, vibrato=(28, 45)), silence(0.05)])


def oiseau_2():
    # Une trille : neuf notes breves qui remontent chacune.
    notes = []
    for k in range(9):
        notes.append(sifflement([3700, 4700], 0.045, harmonique=0.1, attaque=0.006, relache=0.015)
                     * (1.0 - 0.05 * k))
        notes.append(silence(0.024))
    return np.concatenate(notes)


def oiseau_3():
    # Un appel qui monte, comme une question, puis deux "tsip" aigus.
    return np.concatenate([
        sifflement([1900, 2300, 3300], 0.34, vibrato=(12, 30), harmonique=0.25), silence(0.12),
        sifflement([5200, 4600], 0.05, attaque=0.004, relache=0.02), silence(0.07),
        sifflement([5200, 4600], 0.05, attaque=0.004, relache=0.02), silence(0.05)])


def oiseau_4():
    # Un roucoulement grave et doux, trois notes (un oiseau des parasols).
    notes = []
    for f, duree in [(620, 0.22), (560, 0.38), (600, 0.24)]:
        notes.append(sifflement([f * 1.05, f, f * 0.96], duree, vibrato=(7, 8), harmonique=0.45,
                                attaque=0.05, relache=0.09))
        notes.append(silence(0.09))
    return np.concatenate(notes)


# --- Le dragon -----------------------------------------------------------------

def appel_dragon():
    # Appel humain a deux notes, avec souffle et leger vibrato.
    premiere = sifflement([1800, 2250, 2200], 0.30, vibrato=(7, 16),
        harmonique=0.04, attaque=0.025, relache=0.035)
    seconde = sifflement([2200, 2350, 2250, 1950], 0.48, vibrato=(6, 18),
        harmonique=0.04, attaque=0.025, relache=0.07)
    x = np.concatenate([premiere, silence(0.10), seconde, silence(0.08)])
    g = np.random.default_rng(1937)
    souffle = bande(g.standard_normal(len(x)), 1200, 4500)
    return x+souffle*np.abs(x)*0.025


def battement(graine):
    # Un coup d'aile de dragon (joue par scripts/oiseau.gd quand l'aile
    # s'abat) : la membrane se tend d'un coup (claquement bref), pousse une
    # grosse masse d'air (souffle grave qui enfle puis retombe, et un "woumpf"
    # tres grave) et frissonne en se relachant (aigus qui tremblent). Son
    # propre tirage au sort : les sons d'avant restent identiques.
    g = np.random.default_rng(graine)
    d = 0.95
    n = int(d * TAUX)
    u = np.arange(n) / TAUX
    pousse = np.clip(u / 0.16, 0, 1) ** 1.5 * np.exp(-np.clip(u - 0.16, 0, None) / 0.17)
    souffle = bande(g.standard_normal(n), 55, 450, pente=0.7) * pousse
    air = bande(g.standard_normal(n), 380, 1500, pente=0.9) * pousse ** 1.4
    f = 78.0 - 30.0 * np.clip(u / 0.35, 0, 1)
    woumpf = np.sin(2 * np.pi * np.cumsum(f) / TAUX) * np.clip(u / 0.08, 0, 1) * np.exp(-np.clip(u - 0.1, 0, None) / 0.12)
    tension = np.where(u < 0.015, 0.0, np.clip((u - 0.015) / 0.008, 0, 1) * np.exp(-np.clip(u - 0.023, 0, None) / 0.045))
    claque = bande(g.standard_normal(n), 300, 2200, pente=0.4) * tension
    frisson = bande(g.standard_normal(n), 700, 3000, pente=0.8) * (0.5 + 0.5 * np.sin(2 * np.pi * 31 * u)) \
        * np.clip((u - 0.12) / 0.1, 0, 1) * np.exp(-np.clip(u - 0.22, 0, None) / 0.15)
    x = souffle + 0.45 * air + 0.55 * woumpf + 0.35 * claque + 0.12 * frisson
    return x * np.clip((d - u) / 0.12, 0, 1)        # finit en silence


if __name__ == "__main__":
    ecrire("vent", vent(), 0.6)
    ecrire("ressac", ressac(), 0.7)
    ecrire("pluie", pluie(), 0.6)
    ecrire("grillons", grillons(), 0.5)
    ecrire("fond_eau", fond_eau(), 0.7)
    for i, chant in enumerate([oiseau_1, oiseau_2, oiseau_3, oiseau_4], 1):
        ecrire("oiseau_%d" % i, chant(), 0.7)
    for i in (1, 2):
        ecrire("battement_%d" % i, battement(70 + i), 0.8)
    ecrire("appel_dragon", appel_dragon(), 0.65)
    print("SONS dans", SONS)
