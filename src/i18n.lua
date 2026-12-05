-- Textes de l'interface en français, en anglais et en japonais.
-- I18n.t(clé, ...) renvoie le texte dans la langue active ; les arguments
-- remplissent les %s et %d du texte.
local I18n = {
    lang = "en",   -- langue à la première utilisation
    ORDER = { "en", "fr", "ja" },
    NAMES = { fr = "Français", en = "English", ja = "日本語" },
    -- Le japonais demande la police embarquée (voir gfx.lua) : faux si elle manque.
    japaneseAvailable = false,
}

local STRINGS = {}

STRINGS.fr = {
    ["title"] = "ENTRAÎNEUR DE PAD SHMUP",

    -- Actions
    ["action.up"] = "Haut", ["action.down"] = "Bas", ["action.left"] = "Gauche", ["action.right"] = "Droite",
    ["action.fire"] = "Tir", ["action.focus"] = "Secondaire", ["action.bomb"] = "Bombe",
    ["action.auto"] = "Tir auto", ["action.pause"] = "Pause", ["action.restart"] = "Redémarrage",

    -- Difficultés et rotations
    ["diff.1"] = "Facile", ["diff.2"] = "Normal", ["diff.3"] = "Difficile",
    ["rot.0"] = "aucune", ["rot.1"] = "90° horaire", ["rot.3"] = "90° antihoraire",

    -- Directions (dx,dy)
    ["dir.-1,-1"] = "haut-gauche", ["dir.0,-1"] = "haut", ["dir.1,-1"] = "haut-droite",
    ["dir.-1,0"] = "gauche", ["dir.0,0"] = "neutre", ["dir.1,0"] = "droite",
    ["dir.-1,1"] = "bas-gauche", ["dir.0,1"] = "bas", ["dir.1,1"] = "bas-droite",

    -- Panneau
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

    -- Entraînement libre
    ["ready.title"] = "ENTRAÎNEMENT LIBRE",
    ["ready.hint"] = "Déplace-toi et tire pour essayer la disposition.",
    ["ready.start"] = "Redémarrage (%s) ou Entrée : lancer la session de %d s",
    ["ready.keys"] = "F5 : attribuer les touches     Échap : menu",

    -- Résultats
    ["results.title"] = "SESSION TERMINÉE",
    ["results.hits"] = "Impacts reçus", ["results.bombs"] = "Bombes utilisées",
    ["results.graze"] = "Frôlements", ["results.kills"] = "Ennemis détruits",
    ["results.new_best"] = "Nouveau meilleur résultat pour ce profil",
    ["results.previous"] = "Record du profil : %d impacts, %d bombes, %d détruits",
    ["results.again"] = "Redémarrage ou Entrée : rejouer",
    ["results.keys"] = "Tab : tableau comparatif     Échap : menu",

    -- Menu de pause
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

    -- Attribution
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

    -- Renommage
    ["rename.title"] = "NOM DU PROFIL F%d",
    ["rename.keys"] = "Entrée : valider     Échap : annuler",

    -- Tableau comparatif
    ["table.title"] = "TABLEAU COMPARATIF",
    ["table.subtitle"] = "Meilleurs résultats - sessions de %d s",
    ["table.hits"] = "Impacts", ["table.bombs"] = "Bombes", ["table.graze"] = "Frôl.", ["table.kills"] = "Détruits",
    ["table.seed"] = "graine",
    ["table.legend"] = "En vert : meilleur profil (impacts, puis bombes, puis ennemis détruits).",
    ["table.note"] = "Comparer des dispositions n'a de sens qu'avec la même graine.",
    ["table.close"] = "Tab, Entrée ou Échap : fermer",

    -- Messages brefs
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

    -- Mode vagues d'ennemis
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

STRINGS.en = {
    ["title"] = "SHMUP PAD TRAINER",

    ["action.up"] = "Up", ["action.down"] = "Down", ["action.left"] = "Left", ["action.right"] = "Right",
    ["action.fire"] = "Fire", ["action.focus"] = "Focus", ["action.bomb"] = "Bomb",
    ["action.auto"] = "Autofire", ["action.pause"] = "Pause", ["action.restart"] = "Restart",

    ["diff.1"] = "Easy", ["diff.2"] = "Normal", ["diff.3"] = "Hard",
    ["rot.0"] = "none", ["rot.1"] = "90° clockwise", ["rot.3"] = "90° counter-clockwise",

    ["dir.-1,-1"] = "up-left", ["dir.0,-1"] = "up", ["dir.1,-1"] = "up-right",
    ["dir.-1,0"] = "left", ["dir.0,0"] = "neutral", ["dir.1,0"] = "right",
    ["dir.-1,1"] = "down-left", ["dir.0,1"] = "down", ["dir.1,1"] = "down-right",

    ["panel.profile"] = "ACTIVE PROFILE",
    ["panel.settings"] = "%s - %d s - seed %d",
    ["panel.settings_short"] = "%s - %d s - #%d",
    ["panel.ready"] = "READY - FREE PRACTICE",
    ["panel.running"] = "SESSION RUNNING",
    ["panel.done"] = "SESSION OVER",
    ["panel.hits"] = "Hits", ["panel.graze"] = "Grazes",
    ["panel.kills"] = "Kills", ["panel.bombs"] = "Bombs used",
    ["panel.actions"] = "ACTIONS", ["panel.pad_col"] = "gamepad", ["panel.key_col"] = "keyboard",
    ["panel.direction"] = "DIRECTION",
    ["panel.auto_on"] = "Autofire: on", ["panel.auto_off"] = "Autofire: off",
    ["panel.last"] = "LAST RAW INPUT", ["panel.none"] = "none",
    ["panel.pad"] = "GAMEPAD",
    ["panel.as_gamepad"] = "recognised as a gamepad",
    ["panel.as_joystick"] = "recognised as a raw joystick",
    ["panel.no_pad"] = "No gamepad connected", ["panel.keyboard"] = "keyboard active",
    ["panel.save_error"] = "Cannot write the save file",
    ["panel.help1"] = "F5 remap   Tab table",
    ["panel.help2"] = "Esc menu   F12 language",

    ["ready.title"] = "FREE PRACTICE",
    ["ready.hint"] = "Move and shoot to try the layout.",
    ["ready.start"] = "Restart (%s) or Enter: start the %d s session",
    ["ready.keys"] = "F5: remap inputs     Esc: menu",

    ["results.title"] = "SESSION OVER",
    ["results.hits"] = "Hits taken", ["results.bombs"] = "Bombs used",
    ["results.graze"] = "Grazes", ["results.kills"] = "Enemies destroyed",
    ["results.new_best"] = "New best result for this profile",
    ["results.previous"] = "Profile best: %d hits, %d bombs, %d kills",
    ["results.again"] = "Restart or Enter: play again",
    ["results.keys"] = "Tab: comparison table     Esc: menu",

    ["pause.title"] = "PAUSE",
    ["pause.help1"] = "Up / Down: select     Left / Right: change",
    ["pause.help2"] = "Fire or Enter: confirm     Focus, Pause or Esc: resume",
    ["menu.resume"] = "Resume",
    ["menu.restart"] = "Restart session",
    ["menu.remap"] = "Remap inputs",
    ["menu.profile"] = "Profile",
    ["menu.rename"] = "Rename profile",
    ["menu.difficulty"] = "Difficulty",
    ["menu.duration"] = "Session length",
    ["menu.seconds"] = "%d s",
    ["menu.seed"] = "Seed",
    ["menu.rotation"] = "Screen rotation (TATE)",
    ["menu.language"] = "Language",
    ["menu.table"] = "Comparison table",
    ["menu.clear"] = "Clear profile records",
    ["menu.confirm"] = "confirm?",
    ["menu.quit"] = "Quit",

    ["remap.title"] = "INPUT REMAPPING",
    ["remap.conflicts"] = "Conflicts found",
    ["remap.complete"] = "Remapping complete",
    ["remap.prompt"] = "Press the input for:",
    ["remap.progress"] = "action %d of %d",
    ["remap.col_action"] = "ACTION",
    ["remap.col_current"] = "CURRENT (gamepad / keyboard)",
    ["remap.col_new"] = "NEW",
    ["remap.unchanged"] = "unchanged",
    ["remap.conflict"] = "%s is bound to %s",
    ["remap.and"] = " and ",
    ["remap.more"] = "... and %d more conflict(s)",
    ["remap.restart"] = "Backspace: start over",
    ["remap.save_anyway"] = "Enter: save despite the conflicts",
    ["remap.save"] = "Enter or the new Fire input: save",
    ["remap.cancel"] = "Esc: cancel without changing anything",
    ["remap.skip"] = "Tab: skip (keep the current binding)",
    ["remap.reserved"] = "Reserved key, cannot be bound: %s",

    ["rename.title"] = "NAME OF PROFILE F%d",
    ["rename.keys"] = "Enter: confirm     Esc: cancel",

    ["table.title"] = "COMPARISON TABLE",
    ["table.subtitle"] = "Best results - %d s sessions",
    ["table.hits"] = "Hits", ["table.bombs"] = "Bombs", ["table.graze"] = "Grazes", ["table.kills"] = "Kills",
    ["table.seed"] = "seed",
    ["table.legend"] = "Green: best profile (hits, then bombs, then enemies destroyed).",
    ["table.note"] = "Layouts are only comparable on the same seed.",
    ["table.close"] = "Tab, Enter or Esc: close",

    ["notice.profile"] = "Profile F%d: %s",
    ["notice.difficulty"] = "Difficulty: %s",
    ["notice.duration"] = "Session length: %d s",
    ["notice.seed"] = "Seed: %d",
    ["notice.new_seed"] = "New seed: %d",
    ["notice.cleared"] = "Profile records cleared",
    ["notice.saved"] = "Bindings saved",
    ["notice.cancelled"] = "Remapping cancelled, nothing was changed",
    ["notice.pad_on"] = "Gamepad connected: %s",
    ["notice.pad_off"] = "Gamepad disconnected",
    ["notice.language"] = "Language: %s",
    ["notice.no_japanese"] = "Japanese unavailable: font missing from assets/fonts",

    ["mode.session"] = "Bullet patterns", ["mode.waves"] = "Enemy waves",
    ["ready.mode"] = "Mode: %s     Backspace: change",
    ["menu.mode"] = "Mode", ["key.backspace"] = "Backspace",
    ["notice.mode"] = "Mode: %s",
    ["panel.wave"] = "WAVE %d",
    ["panel.waves"] = "Waves", ["panel.escaped"] = "Escaped",
    ["field.wave"] = "Wave %d",
    ["results.waves"] = "Waves cleared", ["results.avg"] = "Average time per wave",
    ["results.escaped"] = "Enemies escaped", ["results.seconds"] = "%s s",
    ["results.previous_waves"] = "Profile best: %d waves, %d hits, %d escaped",
    ["table.subtitle_waves"] = "Enemy waves - %d s sessions",
    ["table.waves"] = "Waves", ["table.escaped"] = "Escaped", ["table.avg"] = "Avg (s)",
    ["table.legend_waves"] = "Green: best profile (waves cleared, then hits, then escaped).",
}

STRINGS.ja = {
    ["title"] = "STGパッドトレーナー",

    ["action.up"] = "上", ["action.down"] = "下", ["action.left"] = "左", ["action.right"] = "右",
    ["action.fire"] = "ショット", ["action.focus"] = "低速", ["action.bomb"] = "ボム",
    ["action.auto"] = "オート", ["action.pause"] = "ポーズ", ["action.restart"] = "リスタート",

    ["diff.1"] = "イージー", ["diff.2"] = "ノーマル", ["diff.3"] = "ハード",
    ["rot.0"] = "なし", ["rot.1"] = "右に90°", ["rot.3"] = "左に90°",

    ["dir.-1,-1"] = "左上", ["dir.0,-1"] = "上", ["dir.1,-1"] = "右上",
    ["dir.-1,0"] = "左", ["dir.0,0"] = "ニュートラル", ["dir.1,0"] = "右",
    ["dir.-1,1"] = "左下", ["dir.0,1"] = "下", ["dir.1,1"] = "右下",

    ["panel.profile"] = "使用中のプロファイル",
    ["panel.settings"] = "%s - %d秒 - シード %d",
    ["panel.settings_short"] = "%s - %d秒 - #%d",
    ["panel.ready"] = "準備中 - フリー練習",
    ["panel.running"] = "セッション中",
    ["panel.done"] = "セッション終了",
    ["panel.hits"] = "被弾", ["panel.graze"] = "かすり",
    ["panel.kills"] = "撃破", ["panel.bombs"] = "ボム使用",
    ["panel.actions"] = "アクション", ["panel.pad_col"] = "パッド", ["panel.key_col"] = "キーボード",
    ["panel.direction"] = "方向",
    ["panel.auto_on"] = "オート連射：オン", ["panel.auto_off"] = "オート連射：オフ",
    ["panel.last"] = "最後の入力", ["panel.none"] = "なし",
    ["panel.pad"] = "コントローラー",
    ["panel.as_gamepad"] = "ゲームパッドとして認識",
    ["panel.as_joystick"] = "汎用ジョイスティックとして認識",
    ["panel.no_pad"] = "コントローラー未接続", ["panel.keyboard"] = "キーボード操作中",
    ["panel.save_error"] = "セーブできません",
    ["panel.help1"] = "F5 キー設定   Tab 比較表",
    ["panel.help2"] = "Esc メニュー   F12 言語",

    ["ready.title"] = "フリー練習",
    ["ready.hint"] = "移動とショットでボタン配置を試そう。",
    ["ready.start"] = "リスタート (%s) か Enter：%d秒セッション開始",
    ["ready.keys"] = "F5：キー設定     Esc：メニュー",

    ["results.title"] = "セッション終了",
    ["results.hits"] = "被弾数", ["results.bombs"] = "ボム使用数",
    ["results.graze"] = "かすり", ["results.kills"] = "撃破数",
    ["results.new_best"] = "このプロファイルの自己ベスト更新",
    ["results.previous"] = "自己ベスト：被弾 %d、ボム %d、撃破 %d",
    ["results.again"] = "リスタート か Enter：もう一度",
    ["results.keys"] = "Tab：比較表     Esc：メニュー",

    ["pause.title"] = "ポーズ",
    ["pause.help1"] = "上 / 下：選択     左 / 右：変更",
    ["pause.help2"] = "ショット か Enter：決定     低速・ポーズ・Esc：再開",
    ["menu.resume"] = "再開",
    ["menu.restart"] = "セッションをリスタート",
    ["menu.remap"] = "キー設定",
    ["menu.profile"] = "プロファイル",
    ["menu.rename"] = "プロファイル名を変更",
    ["menu.difficulty"] = "難易度",
    ["menu.duration"] = "セッション時間",
    ["menu.seconds"] = "%d秒",
    ["menu.seed"] = "シード",
    ["menu.rotation"] = "画面回転（縦画面）",
    ["menu.language"] = "言語 (Language)",
    ["menu.table"] = "比較表",
    ["menu.clear"] = "プロファイルの記録を消去",
    ["menu.confirm"] = "本当に？",
    ["menu.quit"] = "終了",

    ["remap.title"] = "キー設定",
    ["remap.conflicts"] = "重複があります",
    ["remap.complete"] = "設定完了",
    ["remap.prompt"] = "割り当てるボタンを押してください：",
    ["remap.progress"] = "アクション %d / %d",
    ["remap.col_action"] = "アクション",
    ["remap.col_current"] = "現在（パッド / キーボード）",
    ["remap.col_new"] = "新規",
    ["remap.unchanged"] = "変更なし",
    ["remap.conflict"] = "%s は %s に割り当て済み",
    ["remap.and"] = "・",
    ["remap.more"] = "…ほか %d 件の重複",
    ["remap.restart"] = "Backspace：やり直す",
    ["remap.save_anyway"] = "Enter：重複のまま保存",
    ["remap.save"] = "Enter か新しいショットボタン：保存",
    ["remap.cancel"] = "Esc：変更せずキャンセル",
    ["remap.skip"] = "Tab：スキップ（現在の設定を維持）",
    ["remap.reserved"] = "予約済みのキーは割り当てできません：%s",

    ["rename.title"] = "プロファイル F%d の名前",
    ["rename.keys"] = "Enter：決定     Esc：キャンセル",

    ["table.title"] = "比較表",
    ["table.subtitle"] = "ベスト記録 - %d秒セッション",
    ["table.hits"] = "被弾", ["table.bombs"] = "ボム", ["table.graze"] = "かすり", ["table.kills"] = "撃破",
    ["table.seed"] = "シード",
    ["table.legend"] = "緑：ベストのプロファイル（被弾、ボム、撃破の順で比較）",
    ["table.note"] = "ボタン配置の比較は同じシードでのみ有効です。",
    ["table.close"] = "Tab・Enter・Esc：閉じる",

    ["notice.profile"] = "プロファイル F%d：%s",
    ["notice.difficulty"] = "難易度：%s",
    ["notice.duration"] = "セッション時間：%d秒",
    ["notice.seed"] = "シード：%d",
    ["notice.new_seed"] = "新しいシード：%d",
    ["notice.cleared"] = "プロファイルの記録を消去しました",
    ["notice.saved"] = "キー設定を保存しました",
    ["notice.cancelled"] = "キャンセルしました（変更なし）",
    ["notice.pad_on"] = "コントローラー接続：%s",
    ["notice.pad_off"] = "コントローラーが切断されました",
    ["notice.language"] = "言語：%s",
    ["notice.no_japanese"] = "日本語フォントが見つかりません (assets/fonts)",

    ["mode.session"] = "弾幕パターン", ["mode.waves"] = "敵ウェーブ",
    ["ready.mode"] = "モード：%s     Backspace：切替",
    ["menu.mode"] = "モード", ["key.backspace"] = "Backspace",
    ["notice.mode"] = "モード：%s",
    ["panel.wave"] = "ウェーブ %d",
    ["panel.waves"] = "ウェーブ", ["panel.escaped"] = "逃した敵",
    ["field.wave"] = "ウェーブ %d",
    ["results.waves"] = "全滅させたウェーブ", ["results.avg"] = "1ウェーブの平均時間",
    ["results.escaped"] = "逃した敵", ["results.seconds"] = "%s秒",
    ["results.previous_waves"] = "自己ベスト：ウェーブ %d、被弾 %d、逃した敵 %d",
    ["table.subtitle_waves"] = "敵ウェーブ - %d秒セッション",
    ["table.waves"] = "ウェーブ", ["table.escaped"] = "逃走", ["table.avg"] = "平均(秒)",
    ["table.legend_waves"] = "緑：ベストのプロファイル（ウェーブ、被弾、逃した敵の順で比較）",
}

I18n.STRINGS = STRINGS

function I18n.t(key, ...)
    local text = STRINGS[I18n.lang][key] or STRINGS.en[key] or key
    if select("#", ...) > 0 then return string.format(text, ...) end
    return text
end

function I18n.available(lang)
    return STRINGS[lang] ~= nil and (lang ~= "ja" or I18n.japaneseAvailable)
end

-- Change de langue ; renvoie faux si elle n'est pas disponible.
function I18n.set(lang)
    if not I18n.available(lang) then return false end
    I18n.lang = lang
    return true
end

-- Langue suivante ou précédente parmi celles qui sont disponibles.
function I18n.cycle(d)
    local at = 1
    for i, lang in ipairs(I18n.ORDER) do
        if lang == I18n.lang then at = i end
    end
    for _ = 1, #I18n.ORDER do
        at = (at - 1 + d) % #I18n.ORDER + 1
        if I18n.available(I18n.ORDER[at]) then
            I18n.lang = I18n.ORDER[at]
            return I18n.lang
        end
    end
    return I18n.lang
end

return I18n
