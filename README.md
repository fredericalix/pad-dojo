# Entraîneur de pad shmup

Banc d'essai pour manette leverless (tout-boutons) : un shoot'em up vertical
minimaliste qui sert à essayer plusieurs dispositions de touches, à jouer une
session courte, puis à comparer les dispositions entre elles.

Écrit pour LÖVE 11.5, en Lua pur, sans image ni son : tout est dessiné avec des
formes simples. L'interface existe en français, en anglais et en japonais ; le
seul fichier embarqué est la police japonaise.

## Lancer le programme

Il faut LÖVE 11.5 (<https://love2d.org>). Le programme se lance avec la
commande `love` suivie du dossier du projet.

### Windows

1. Installer LÖVE 11.5 avec l'installeur du site.
2. Dans un terminal :

   ```
   "C:\Program Files\LOVE\love.exe" C:\chemin\vers\shmup-training
   ```

   On peut aussi glisser le dossier du projet sur `love.exe`.

### Ubuntu

```
sudo apt install love
love /chemin/vers/shmup-training
```

Vérifier la version avec `love --version`. Si le paquet de la distribution est
plus ancien que 11.5, utiliser l'AppImage du site :

```
chmod +x love-11.5-x86_64.AppImage
./love-11.5-x86_64.AppImage /chemin/vers/shmup-training
```

### macOS

Copier `love.app` dans `/Applications`, puis :

```
/Applications/love.app/Contents/MacOS/love /chemin/vers/shmup-training
```

## Manette

Toute manette vue par le système fonctionne. Une manette XInput (par exemple
une Haute42 sous GP2040-CE) est reconnue comme gamepad ; sinon le programme
lit directement les boutons, le hat et les axes. Le branchement et le
débranchement à chaud sont gérés.

Le panneau affiche en permanence l'identifiant de la dernière entrée reçue :

| Identifiant | Signification |
|---|---|
| `pad:a`, `pad:dpup`, `pad:leftshoulder` | bouton d'un gamepad reconnu |
| `pad:leftx+`, `pad:triggerleft+` | axe ou gâchette d'un gamepad reconnu |
| `joy:b3` | bouton 3 d'un joystick brut |
| `joy:h1u` | hat 1 vers le haut (`u`, `d`, `l`, `r`) |
| `joy:a2-` | axe 2 poussé dans le sens négatif |
| `key:space` | touche du clavier |

Les dix actions sont réattribuables, directions comprises : une direction peut
être placée sur n'importe quel bouton. Si deux directions opposées sont tenues
en même temps, la dernière entrée l'emporte.

Tant que les directions restent sur la croix, le firmware de la manette nettoie
lui-même les directions opposées (réglage SOCD) avant que le programme ne les
voie. Placées sur d'autres boutons, c'est la règle ci-dessus qui s'applique.

## Touches du clavier

### Touches fixes

| Touche | Effet |
|---|---|
| F1 à F4 | choisir le profil de disposition |
| F5 | attribuer les touches du profil actif |
| F6 | renommer le profil actif |
| F7 | changer de difficulté (Facile, Normal, Difficile) |
| F8 | durée de session : 60 ou 120 secondes |
| F9 | nouvelle graine aléatoire |
| F10 | rotation de l'écran (TATE) : aucune, 90° horaire, 90° antihoraire |
| F11 | plein écran |
| F12 | langue : anglais, français, japonais |
| Retour arrière | mode d'entraînement : motifs de projectiles ou vagues d'ennemis |
| Tab | tableau comparatif des quatre profils |
| Entrée | lancer ou relancer la session, valider dans les menus |
| Échap | menu de pause, ou fermer l'écran en cours |

Tous ces réglages sont aussi dans le menu de pause, utilisable à la manette
(pratique sur un portable où les touches F demandent la touche Fn).

### Repli clavier (jouer sans manette)

Ces touches sont repérées par leur position physique. La colonne AZERTY indique
la touche correspondante sur un clavier français.

| Action | QWERTY | AZERTY |
|---|---|---|
| Haut, Bas, Gauche, Droite | flèches | flèches |
| Tir | Z | W |
| Secondaire (focus) | Maj gauche | Maj gauche |
| Bombe | X | X |
| Tir auto | C | C |
| Pause | P | P |
| Redémarrage | R | R |

Elles sont réattribuables comme celles de la manette.

## Langues (F12)

Le programme démarre en anglais à la première utilisation. F12, ou la ligne
« Langue » du menu de pause, fait défiler l'anglais, le français et le
japonais. Le choix est conservé dans la sauvegarde.

La police par défaut de LÖVE ne contient aucun caractère japonais. Le projet
embarque donc Noto Sans JP (`assets/fonts/NotoSansJP-Regular.otf`, 4,5 Mo),
distribuée sous licence SIL Open Font License 1.1 : le texte de la licence est
dans `assets/fonts/OFL.txt` et doit accompagner la police si le projet est
redistribué. Le rendu est ainsi le même sur Windows, Ubuntu et macOS.

Le texte latin garde la police par défaut de LÖVE ; Noto Sans JP ne sert que
pour les caractères japonais. Les noms de profil peuvent aussi être saisis en
japonais, quelle que soit la langue de l'interface.

Si le fichier de police est supprimé, le programme fonctionne toujours : le
japonais n'est simplement plus proposé.

## Mode attribution (F5)

Le programme demande les dix actions l'une après l'autre et capture la
prochaine entrée, quelle qu'elle soit : bouton, direction de hat, axe ou touche
du clavier. Une entrée de manette remplace l'attribution manette de l'action,
une touche du clavier remplace son attribution clavier.

- **Tab** : passer l'action et garder son attribution actuelle.
- **Échap** : annuler sans rien modifier.
- À la fin, un récapitulatif signale les conflits (une même entrée pour deux
  actions). **Retour arrière** recommence, **Entrée** enregistre.

## Sessions et mesures

Au lancement, le programme est en entraînement libre : pas d'ennemis, pas de
chronomètre. **Redémarrage** ou **Entrée** lance une session chronométrée ;
**Redémarrage** la relance à tout moment.

- Il n'y a ni mort ni game over : un impact incrémente un compteur et donne une
  courte invulnérabilité.
- Trois bombes par session, avec un délai de recharge de 1,5 s.
- En fin de session : impacts reçus, bombes utilisées, frôlements et ennemis
  détruits.
- La graine fixe la séquence des vagues : même graine et même difficulté
  donnent exactement la même séquence, pour comparer deux dispositions à
  armes égales.
- Le meilleur résultat de chaque profil est conservé par mode, par difficulté
  et par durée. Classement : moins d'impacts, puis moins de bombes, puis plus
  d'ennemis détruits, puis plus de frôlements.

## Mode « Vagues d'ennemis »

**Retour arrière** (hors session) ou la ligne « Mode » du menu de pause bascule
entre deux entraînements :

- **Motifs de projectiles** : le mode d'origine, où il faut surtout esquiver.
- **Vagues d'ennemis** : des formations de vaisseaux se succèdent, et la vague
  suivante part dès que la précédente est détruite ou sortie de l'écran. Plus
  on réagit vite, plus on affronte de vagues dans le temps imparti.

Chaque formation fait travailler un geste :

| Formation | Ce qu'elle exerce |
|---|---|
| Colonne | s'aligner vite sous une file de vaisseaux |
| Rangée | balayer toute la largeur en tirant |
| V | viser la pointe puis les ailes |
| Traversée | intercepter des vaisseaux qui filent d'un bord à l'autre |
| Piqué | esquiver : les losanges clignotent puis foncent sur le joueur |
| Pince | nettoyer un bord, puis traverser l'écran vers l'autre |
| Blindé | tenir le tir resserré (focus) sur un gros vaisseau avant qu'il reparte |

Les sept premières vagues passent en revue les sept formations ; la suite est
tirée de la graine, donc identique d'une disposition à l'autre. La vitesse
augmente de 2 % par vague. En Facile, seuls les blindés tirent ; en Normal et
en Difficile, certains vaisseaux lâchent un ou deux tirs visés.

En fin de session : vagues nettoyées (aucun vaisseau échappé), temps moyen par
vague nettoyée, ennemis échappés, impacts. Les records de ce mode sont séparés
de ceux des motifs ; le tableau comparatif affiche ceux du mode en cours.
Classement : plus de vagues nettoyées, puis moins d'impacts, puis moins
d'ennemis échappés.

## Sauvegarde

Profils, réglages et records sont enregistrés automatiquement dans
`sauvegarde.lua`, dans le dossier de sauvegarde de LÖVE :

- Windows : `%APPDATA%\LOVE\shmup-training`
- Ubuntu : `~/.local/share/love/shmup-training`
- macOS : `~/Library/Application Support/LOVE/shmup-training`

Supprimer ce fichier remet tout à zéro.

## Structure du projet

| Fichier | Rôle |
|---|---|
| `conf.lua` | fenêtre, vsync, dossier de sauvegarde |
| `main.lua` | callbacks LÖVE, boucle à pas fixe de 60 Hz, machine d'états |
| `src/input.lua` | entrées brutes, attributions, état des actions |
| `src/remap.lua` | mode attribution |
| `src/profiles.lua` | profils, réglages, records, sauvegarde |
| `src/game.lua` | logique de jeu et mesures |
| `src/patterns.lua` | motifs de projectiles et calendrier du mode motifs |
| `src/waves.lua` | formations du mode « Vagues d'ennemis » |
| `src/menu.lua` | menu de pause |
| `src/render.lua` | mise à l'échelle, rotation, aire de jeu, écrans superposés |
| `src/panel.lua` | panneau d'informations |
| `src/gfx.lua` | palette, polices et texte |
| `src/i18n.lua` | textes de l'interface dans les trois langues |
| `assets/fonts/` | police japonaise Noto Sans JP et sa licence |
