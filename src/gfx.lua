-- Utilitaires d'affichage partagés : palette, polices et texte.
-- Tout le dessin se fait en coordonnées logiques ; les polices sont créées à
-- la taille réelle en pixels pour rester nettes quelle que soit l'échelle.
local utf8 = require("utf8")

local Gfx = { scale = 1 }

Gfx.C = {
    bg      = { 0.04, 0.05, 0.08 },
    field   = { 0.02, 0.03, 0.07 },
    grid    = { 0.09, 0.12, 0.21 },
    panel   = { 0.08, 0.09, 0.14 },
    line    = { 0.24, 0.28, 0.42 },
    text    = { 0.93, 0.95, 1.00 },
    dim     = { 0.56, 0.61, 0.74 },
    accent  = { 0.35, 0.85, 1.00 },
    good    = { 0.35, 1.00, 0.50 },
    warn    = { 1.00, 0.78, 0.20 },
    bad     = { 1.00, 0.35, 0.40 },
    -- Joueur et ses tirs : bleu clair.
    player  = { 0.45, 0.95, 1.00 },
    shot    = { 0.55, 0.75, 1.00 },
    -- Ennemis.
    square  = { 0.95, 0.30, 0.30 },
    diamond = { 0.72, 0.45, 1.00 },
    big     = { 1.00, 0.55, 0.15 },
    -- Projectiles ennemis : une couleur vive par famille de motifs.
    aimed   = { 1.00, 0.20, 0.65 },
    ring    = { 1.00, 0.82, 0.10 },
    fan     = { 0.30, 1.00, 0.35 },
}

local fonts, fontCount = {}, 0

----------------------------------------------------------------------------
-- Police japonaise
----------------------------------------------------------------------------
-- La police par défaut de LÖVE ne contient aucun caractère japonais : le
-- projet embarque Noto Sans JP (licence OFL, voir assets/fonts/OFL.txt).
-- Elle sert de secours pour les caractères absents de la police par défaut ;
-- le latin garde donc le même aspect dans les trois langues.

local JAPANESE_FONT = "assets/fonts/NotoSansJP-Regular.otf"
local cjkData = nil      -- contenu de la police, lu une seule fois

-- Charge la police japonaise. Renvoie faux si le fichier manque ou est illisible.
function Gfx.loadJapaneseFont()
    if not love.filesystem.getInfo(JAPANESE_FONT) then return false end
    local ok, usable = pcall(function()
        local data = love.filesystem.newFileData(JAPANESE_FONT)
        if love.graphics.newFont(data, 12):hasGlyphs("あア漢字。") then
            cjkData = data
            return true
        end
        return false
    end)
    if ok and usable then
        fonts, fontCount = {}, 0
        return true
    end
    return false
end

----------------------------------------------------------------------------
-- Texte
----------------------------------------------------------------------------

function Gfx.setScale(s)
    Gfx.scale = s
end

function Gfx.font(size)
    local px = math.max(6, math.floor(size * Gfx.scale + 0.5))
    local f = fonts[px]
    if not f then
        -- Le cache est vidé de temps en temps (redimensionnement continu de la fenêtre).
        if fontCount >= 48 then fonts, fontCount = {}, 0 end
        f = love.graphics.newFont(px)
        if cjkData then
            local ok, fallback = pcall(love.graphics.newFont, cjkData, px)
            if ok then f:setFallbacks(fallback) end
        end
        fonts[px] = f
        fontCount = fontCount + 1
    end
    return f
end

function Gfx.color(c, alpha)
    love.graphics.setColor(c[1], c[2], c[3], alpha or 1)
end

-- Écrit un texte en coordonnées logiques. Avec « align » et « width », le texte
-- est aligné (et replié) dans la largeur donnée.
function Gfx.text(str, x, y, size, align, width)
    local s = Gfx.scale
    love.graphics.setFont(Gfx.font(size))
    x = math.floor(x * s + 0.5) / s
    y = math.floor(y * s + 0.5) / s
    if align then
        love.graphics.printf(str, x, y, width * s, align, 0, 1 / s, 1 / s)
    else
        love.graphics.print(str, x, y, 0, 1 / s, 1 / s)
    end
end

function Gfx.width(str, size)
    return Gfx.font(size):getWidth(str) / Gfx.scale
end

-- Tronque un texte trop long pour la largeur donnée.
function Gfx.fit(str, size, maxWidth)
    if Gfx.width(str, size) <= maxWidth then return str end
    local n = utf8.len(str) or #str
    while n > 1 do
        n = n - 1
        local stop = (utf8.offset(str, n + 1) or (#str + 1)) - 1
        local cut = str:sub(1, stop) .. ".."
        if Gfx.width(cut, size) <= maxWidth then return cut end
    end
    return ".."
end

return Gfx
