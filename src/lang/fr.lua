-- Interface strings: French. Flat table key -> string; %s and %d are
-- filled in by I18n.t.
return {
    ["title"] = "PAD DOJO",

    -- Actions
    ["action.up"] = "Haut", ["action.down"] = "Bas", ["action.left"] = "Gauche", ["action.right"] = "Droite",
    ["action.fire"] = "Tir", ["action.focus"] = "Secondaire", ["action.bomb"] = "Bombe",
    ["action.auto"] = "Tir auto", ["action.pause"] = "Pause", ["action.restart"] = "Redémarrage",

    -- Difficulties and rotations
    ["diff.1"] = "Facile", ["diff.2"] = "Normal", ["diff.3"] = "Difficile",
    ["rot.0"] = "aucune", ["rot.1"] = "90° horaire", ["rot.3"] = "90° antihoraire",

    -- Directions (dx,dy)
    ["dir.-1,-1"] = "haut-gauche", ["dir.0,-1"] = "haut", ["dir.1,-1"] = "haut-droite",
    ["dir.-1,0"] = "gauche", ["dir.0,0"] = "neutre", ["dir.1,0"] = "droite",
    ["dir.-1,1"] = "bas-gauche", ["dir.0,1"] = "bas", ["dir.1,1"] = "bas-droite",

    -- Panel
    ["panel.profile"] = "PROFIL ACTIF",
    ["panel.settings"] = "%s - %d s - graine %d",
    ["panel.settings_short"] = "%s - %d s - #%d",
    ["panel.ready"] = "PRÊT - ENTRAÎNEMENT LIBRE",
    ["panel.running"] = "SESSION EN COURS",
    ["panel.done"] = "SESSION TERMINÉE",
    ["panel.hits"] = "Impacts", ["panel.graze"] = "Frôlements",
    ["panel.kills"] = "Détruits", ["panel.bombs"] = "Bombes util.",
    ["panel.actions"] = "ACTIONS", ["panel.pad_col"] = "manette", ["panel.key_col"] = "clavier",
    ["panel.direction"] = "DIRECTION",
    ["panel.auto_on"] = "Tir auto : activé", ["panel.auto_off"] = "Tir auto : désactivé",
    ["panel.last"] = "DERNIÈRE ENTRÉE BRUTE", ["panel.none"] = "aucune",
    ["panel.pad"] = "MANETTE",
    ["panel.as_gamepad"] = "reconnue comme gamepad",
    ["panel.as_joystick"] = "reconnue comme joystick brut",
    ["panel.no_pad"] = "Aucune manette branchée", ["panel.keyboard"] = "clavier actif",
    ["panel.save_error"] = "Sauvegarde impossible",
    ["panel.help1"] = "F5 attribuer   Tab tableau",
    ["panel.help2"] = "Échap menu   F12 langue",

    -- Free practice
    ["ready.title"] = "ENTRAÎNEMENT LIBRE",
    ["ready.hint"] = "Déplace-toi et tire pour essayer la disposition.",
    ["ready.start"] = "Redémarrage (%s) ou Entrée : lancer la session de %d s",
    ["ready.keys"] = "F5 : attribuer les touches     Échap : menu",

    -- Results
    ["results.title"] = "SESSION TERMINÉE",
    ["results.hits"] = "Impacts reçus", ["results.bombs"] = "Bombes utilisées",
    ["results.graze"] = "Frôlements", ["results.kills"] = "Ennemis détruits",
    ["results.new_best"] = "Nouveau meilleur résultat pour ce profil",
    ["results.previous"] = "Record du profil : %d impacts, %d bombes, %d détruits",
    ["results.again"] = "Redémarrage ou Entrée : rejouer",
    ["results.keys"] = "Tab : tableau comparatif     Échap : menu",

    -- Pause menu
    ["pause.title"] = "PAUSE",
    ["pause.help1"] = "Haut / Bas : choisir     Gauche / Droite : modifier",
    ["pause.help2"] = "Tir ou Entrée : valider     Secondaire, Pause ou Échap : reprendre",
    ["menu.resume"] = "Reprendre",
    ["menu.restart"] = "Redémarrer la session",
    ["menu.remap"] = "Attribuer les touches",
    ["menu.profile"] = "Profil",
    ["menu.rename"] = "Renommer le profil",
    ["menu.difficulty"] = "Difficulté",
    ["menu.duration"] = "Durée de session",
    ["menu.seconds"] = "%d s",
    ["menu.seed"] = "Graine",
    ["menu.rotation"] = "Rotation de l'écran (TATE)",
    ["menu.language"] = "Langue (Language)",
    ["menu.table"] = "Tableau comparatif",
    ["menu.clear"] = "Effacer les records du profil",
    ["menu.confirm"] = "confirmer ?",
    ["menu.quit"] = "Quitter",

    -- Remap
    ["remap.title"] = "ATTRIBUTION DES TOUCHES",
    ["remap.conflicts"] = "Conflits détectés",
    ["remap.complete"] = "Attribution terminée",
    ["remap.prompt"] = "Appuie sur la touche pour :",
    ["remap.progress"] = "action %d sur %d",
    ["remap.col_action"] = "ACTION",
    ["remap.col_current"] = "ACTUEL (manette / clavier)",
    ["remap.col_new"] = "NOUVEAU",
    ["remap.unchanged"] = "inchangé",
    ["remap.conflict"] = "%s est attribué à %s",
    ["remap.and"] = " et ",
    ["remap.more"] = "... et %d autre(s) conflit(s)",
    ["remap.restart"] = "Retour arrière : recommencer",
    ["remap.save_anyway"] = "Entrée : enregistrer malgré les conflits",
    ["remap.save"] = "Entrée ou nouvelle touche de Tir : enregistrer",
    ["remap.cancel"] = "Échap : annuler sans rien modifier",
    ["remap.skip"] = "Tab : passer (garder l'attribution actuelle)",
    ["remap.reserved"] = "Touche réservée, non attribuable : %s",

    -- Rename
    ["rename.title"] = "NOM DU PROFIL F%d",
    ["rename.keys"] = "Entrée : valider     Échap : annuler",

    -- Comparison table
    ["table.title"] = "TABLEAU COMPARATIF",
    ["table.subtitle"] = "Meilleurs résultats - sessions de %d s",
    ["table.hits"] = "Impacts", ["table.bombs"] = "Bombes", ["table.graze"] = "Frôl.", ["table.kills"] = "Détruits",
    ["table.seed"] = "graine",
    ["table.legend"] = "En vert : meilleur profil (impacts, puis bombes, puis ennemis détruits).",
    ["table.note"] = "Comparer des dispositions n'a de sens qu'avec la même graine.",
    ["table.close"] = "Tab, Entrée ou Échap : fermer",

    -- Short notices
    ["notice.profile"] = "Profil F%d : %s",
    ["notice.difficulty"] = "Difficulté : %s",
    ["notice.duration"] = "Durée de session : %d s",
    ["notice.seed"] = "Graine : %d",
    ["notice.new_seed"] = "Nouvelle graine : %d",
    ["notice.cleared"] = "Records du profil effacés",
    ["notice.saved"] = "Attributions enregistrées",
    ["notice.cancelled"] = "Attribution annulée, rien n'a été modifié",
    ["notice.pad_on"] = "Manette branchée : %s",
    ["notice.pad_off"] = "Manette débranchée",
    ["notice.language"] = "Langue : %s",
    ["notice.no_japanese"] = "Japonais indisponible : police introuvable dans assets/fonts",

    -- Enemy waves mode
    ["mode.session"] = "Motifs de projectiles", ["mode.waves"] = "Vagues d'ennemis",
    ["ready.mode"] = "Mode : %s     Retour arrière : changer",
    ["menu.mode"] = "Mode", ["key.backspace"] = "Retour arrière",
    ["notice.mode"] = "Mode : %s",
    ["panel.wave"] = "VAGUE %d",
    ["panel.waves"] = "Vagues", ["panel.escaped"] = "Échappés",
    ["field.wave"] = "Vague %d",
    ["results.waves"] = "Vagues nettoyées", ["results.avg"] = "Temps moyen par vague",
    ["results.escaped"] = "Ennemis échappés", ["results.seconds"] = "%s s",
    ["results.previous_waves"] = "Record du profil : %d vagues, %d impacts, %d échappés",
    ["table.subtitle_waves"] = "Vagues d'ennemis - sessions de %d s",
    ["table.waves"] = "Vagues", ["table.escaped"] = "Échap.", ["table.avg"] = "Moy. (s)",
    ["table.legend_waves"] = "En vert : meilleur profil (vagues nettoyées, puis impacts, puis échappés).",
}
