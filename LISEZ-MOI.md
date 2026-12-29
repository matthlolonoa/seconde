# 365 Secondes : installation sur iPhone depuis Windows

Compte environ une heure la première fois. Il faut un iPhone sous iOS 17 ou plus récent, son câble et un PC.

## 1. Fabriquer l'appli (sur le PC)

Apple impose un Mac pour compiler une appli. GitHub en prête un gratuitement pour les projets publics.

1. Crée un compte sur https://github.com, puis un nouveau dépôt **Public** nommé `seconde`. Il ne contient que le code, jamais tes vidéos.
2. Décompresse `seconde-appli.zip` (clic droit, Extraire tout).
3. Dans le dépôt, clique sur **uploading an existing file**. Fais glisser **tout le contenu** du dossier décompressé, y compris le dossier `.github`, puis clique sur **Commit changes**.
4. Ouvre l'onglet **Actions**. La fabrication démarre seule et prend quelques minutes.
5. Coche verte : ouvre la ligne, descends à **Artifacts**, télécharge **Seconde** et décompresse-le. Tu obtiens `Seconde.ipa`.

**Croix rouge :** ouvre la ligne et copie dans Claude le texte sous « Erreurs a copier dans Claude ».

**Rien dans Actions :** le dossier `.github` n'a pas été envoyé. Clique sur **Add file > Create new file**, nomme le fichier `.github/workflows/build.yml` et colle le contenu du fichier du même nom.

## 2. Installer l'appli sur l'iPhone

1. Installe **iTunes** et **iCloud** depuis le site d'Apple, pas depuis le Microsoft Store, puis **Sideloadly** depuis https://sideloadly.io.
2. Branche l'iPhone, déverrouille-le et touche **Se fier**.
3. Dans Sideloadly, dépose `Seconde.ipa`, saisis ton identifiant Apple, active l'actualisation automatique et clique sur **Start**.
4. Sur l'iPhone, ouvre **Réglages > Général > VPN et gestion de l'appareil** et fais confiance à ton identifiant.
5. Si l'iPhone le demande, active **Réglages > Confidentialité et sécurité > Mode développeur**, puis redémarre.

Sideloadly n'est pas un logiciel d'Apple et demande le mot de passe de ton compte Apple. Un identifiant Apple secondaire, déjà connecté une fois sur un appareil, limite le risque.

## 3. La limite des 7 jours

Avec un compte Apple gratuit, l'appli cesse de s'ouvrir après 7 jours si elle n'est pas renouvelée.

- **Gratuit :** Sideloadly la renouvelle si le PC est allumé et voit l'iPhone (câble ou même Wi-Fi). Vérifie-le chaque semaine.
- **Payant :** le programme développeur Apple (99 $ par an) porte la durée à un an.

Si elle expire, relance l'installation avec **le même fichier et le même identifiant Apple**. **Ne supprime jamais l'appli de l'iPhone :** ses clips partiraient avec elle.

## 4. À tester avant le 1er janvier

- [ ] Réglages (tout en bas du calendrier) > Tester une notification, écran verrouillé, puis touche-la.
- [ ] Filmer une prise, choisir la seconde, vérifier la copie dans Photos.
- [ ] Filmer un deuxième jour, puis Films > Essais > Assembler.
- [ ] Toucher un jour vide passé et importer une vidéo.
- [ ] Faire un bilan, chercher une chanson, puis ouvrir l'onglet Stats.
- [ ] Choisir 4K ou 1080p, et ne plus y toucher.

## 5. Pendant l'année

- **Ouvre l'appli au moins toutes les deux semaines.** iOS limite les notifications programmées à l'avance ; l'appli en prépare 20 jours à chaque ouverture.
- **Chaque mois, copie clips et bilans sur ton PC :** branche l'iPhone, puis iTunes > iPhone > Partage de fichiers > 365 Secondes > `Clips` et `Bilan`.
- **iPhone perdu ou changé :** réinstalle l'appli, puis Réglages > Restaurer clips et bilans.
- **Chanson du jour :** cherche un titre, ou colle un lien copié dans Spotify (Partager > Copier le lien).
- **Vie privée :** tes bilans restent sur l'iPhone et dans ses sauvegardes. Seuls partent sur Internet ta recherche de chanson (Apple ou Spotify), ta position arrondie à 10 km environ pour la météo (Open-Meteo), la lecture du calendrier des matchs de Nantes (FotMob, sinon ESPN) et ta position pour trouver la ville (Apple).

## Modifier l'appli

Les horaires, le délai du rappel, la durée de prise, la cadence, et l'échelle de notes sont en haut de `Sources/Planning.swift`. Chaque modification sur GitHub refabrique l'appli.
