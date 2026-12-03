-- The armory's stage: the player (or their pet) as a 3D model with wai's own camera. A ModelScene
-- holds one actor; the camera sits in front of it and looks at one height on the model. A view is
-- that height (a fraction of the model's bounding box: 0 its feet, 1 the top of its head), how much
-- of the model fills the screen's height, a turn of the model and a pitch. Each value eases toward
-- the view's every frame, so moving between pieces of gear glides; a piece with `spin` then turns
-- slowly. Clients without a ModelScene get a PlayerModel that only turns and zooms to the face.
-- All plain widget API, every call guarded (A.method): a missing method costs a feature, not the screen.

local _, ns = ...
local A = ns.armory

local S = {}
A.scene = S

local method = A.method
local PI = math.pi

-- The actor's yaw that faces the camera, and the camera's (it sits on +X looking back down -X).
local FACE, CAMERA = 0, PI
-- The scene's field of view is horizontal: seen in game (nightly.68), framing by it as a vertical one
-- came out closer by almost exactly the stage's aspect ratio.
local FOV = 0.6
local SPIN = 0.32 -- radians a second
S.FOV = FOV

-- Where each piece sits on a standing character. at: height (0 feet, 1 head), span: how much of the
-- model's height fills the screen, turn: radians from facing you (positive turns its left side to
-- you), pitch: the camera looking down. spin: turn slowly once there. weapon: draw it.
S.VIEWS = {
    -- Seen in game: the box comes out smaller than the body plus what's on its back (a polearm),
    -- so the whole view is set wide, the body a little low, to keep both inside the stage.
    full = { at = 0.5, span = 2.05, turn = 0.38, lift = -0.045 },
    -- The pet tab: the camera crosses to the pet standing beside you.
    pet = { subject = "pet", at = 0.5, span = 2.3, turn = 0.9, lift = -0.06 },
    -- Beside a page (reputation, skills, honor): the whole character, a third of the way in from the left.
    -- you (and your pet, behind you to the left) centred in the left pane beside a page.
    aside = { at = 0.5, span = 2.15, turn = 0.55, lift = -0.04, side = -0.29 },
    Head = { at = 0.9, span = 0.3, turn = 0.3, spin = true },
    Neck = { at = 0.79, span = 0.3, turn = 0.15 },
    Shoulder = { at = 0.8, span = 0.44, turn = 0.8, spin = true },
    Back = { at = 0.62, span = 0.78, turn = PI - 0.4, spin = true },
    Chest = { at = 0.67, span = 0.46, turn = 0.3, spin = true },
    Shirt = { at = 0.66, span = 0.46, turn = 0.3, spin = true },
    Tabard = { at = 0.6, span = 0.62, turn = 0.2, spin = true },
    Wrist = { at = 0.5, span = 0.4, turn = 1.15, spin = true },
    Hands = { at = 0.47, span = 0.44, turn = 0.95, spin = true },
    Waist = { at = 0.53, span = 0.4, turn = 0.35, spin = true },
    Legs = { at = 0.3, span = 0.62, turn = 0.4, spin = true },
    Feet = { at = 0.07, span = 0.34, turn = 0.65, pitch = 0.22, spin = true },
    Finger0 = { at = 0.47, span = 0.4, turn = 1.05 },
    Finger1 = { at = 0.47, span = 0.4, turn = -1.05 },
    Trinket0 = { at = 0.52, span = 1.0, turn = 0.4 },
    Trinket1 = { at = 0.52, span = 1.0, turn = 0.4 },
    MainHand = { at = 0.58, span = 1.02, turn = 0.6, weapon = 16 },
    SecondaryHand = { at = 0.58, span = 1.02, turn = -0.45, weapon = 17 },
    Ranged = { at = 0.62, span = 1.02, turn = 0.85, weapon = 18 },
    Ammo = { at = 0.62, span = 1.02, turn = 0.85, weapon = 18 },
}

-- h, z0, cx, cy: the box of whoever the camera looks at (the player's or the pet's, in the scene's
-- space), eased like the rest so the camera glides from one to the other. A human's until loaded.
local cur = { at = 0.5, span = 2.05, turn = 0.38, pitch = 0.03, lift = -0.045, zoom = 1, side = 0, h = 2, z0 = 0, cx = 0, cy = 0 }
local goal = { at = 0.5, span = 2.05, turn = 0.38, pitch = 0.03, lift = -0.045, zoom = 1, side = 0, h = 2, z0 = 0, cx = 0, cy = 0 }
S.cur, S.goal = cur, goal
S.offset, S.offsetGoal = 0, 0 -- extra turn from dragging and spinning
S.box = {} -- subject -> { h, z0, cx, cy }, once its model has loaded
S.subject = "player"
-- The pet stands well behind you and to your left with a gap (models draw over the window's text, so
-- it keeps clear of you and of the left gear column), smaller with the depth, posed three-quarters
-- towards the camera with its head turned towards you. Its yaw was read off two shots in game: a
-- hunter's cat at 0.95 showed its face, head to the right; at 0.6 its back, head away.
local PET_SIDE, PET_BACK, PET_YAW = -0.55, 3.0, 1.15
local REST = { player = 0.38, pet = PET_YAW }

-- Animations (AnimationDataEnum): standing, and each weapon's ready stance.
local ANIM = { stand = 0, ready1h = 26, ready2h = 27, ready2hl = 28, bow = 29, rifle = 48, wand = 51 }
S.ANIM = ANIM

-- Building -------------------------------------------------------------------------------------------------

local function lights(scene)
    method(scene, "SetLightVisible", true)
    method(scene, "SetLightType", (Enum and Enum.ModelLightType and Enum.ModelLightType.Directional) or 1)
    -- From in front, above and to one side, warm; a cool ambient keeps the far side readable.
    method(scene, "SetLightDirection", -0.62, 0.42, -0.66)
    method(scene, "SetLightAmbientColor", 0.52, 0.52, 0.58)
    method(scene, "SetLightDiffuseColor", 0.98, 0.9, 0.78)
end

function S.build(parent)
    local ok, scene = pcall(CreateFrame, "ModelScene", nil, parent)
    if ok and scene and type(scene.CreateActor) == "function" then
        local actor = method(scene, "CreateActor")
        if actor then
            S.kind, S.frame, S.actor = "scene", scene, actor
            scene:SetAllPoints(parent)
            method(scene, "SetCameraFieldOfView", FOV)
            method(scene, "SetCameraNearClip", 0.05)
            method(scene, "SetCameraFarClip", 200)
            lights(scene)
            method(actor, "SetUseCenterForOrigin", false, false, false)
            method(actor, "SetPosition", 0, 0, 0)
            local pet = method(scene, "CreateActor")
            if pet then
                method(pet, "SetUseCenterForOrigin", false, false, false)
                method(pet, "Hide")
                S.pet = pet
            end
            return scene
        end
    end
    -- No ModelScene: a PlayerModel turns and zooms to the face, nothing finer.
    local model = CreateFrame("PlayerModel", nil, parent)
    model:SetAllPoints(parent)
    S.kind, S.frame, S.actor = "model", model, nil
    return model
end

-- Loading ---------------------------------------------------------------------------------------------------

local function box(actor)
    if method(actor, "IsLoaded") == false then return nil end
    local a, b, c, d, e, f = method(actor, "GetActiveBoundingBox")
    local x0, y0, z0, x1, y1, z1
    if type(a) == "table" and type(b) == "table" then
        x0, y0, z0, x1, y1, z1 = a.x, a.y, a.z, b.x, b.y, b.z
    else
        x0, y0, z0, x1, y1, z1 = a, b, c, d, e, f
    end
    for _, v in ipairs({ x0, y0, z0, x1, y1, z1 }) do
        if type(A.plain(v)) ~= "number" then return nil end
    end
    if z1 - z0 < 0.1 or z1 - z0 > 60 then return nil end
    return x0, y0, z0, x1, y1, z1
end

-- Reads each model's size once it's loaded: the camera frames heights as fractions of it. The pet's
-- box is moved to where it stands, and framed by the larger of its height and its length (seen turned).
function S.bounds()
    if S.kind ~= "scene" then return end
    local x0, y0, z0, x1, y1, z1 = box(S.actor)
    if x0 and not S.box.player then
        S.box.player = { h = z1 - z0, z0 = z0, cx = (x0 + x1) / 2, cy = (y0 + y1) / 2 }
        S.placePet()
    end
    if S.pet and S.petShown and S.box.player and not S.box.pet then
        x0, y0, z0, x1, y1, z1 = box(S.pet)
        if x0 then
            local px, py = S.petPosition()
            local long = math.max(x1 - x0, y1 - y0)
            S.box.pet = { h = math.max(z1 - z0, long * 0.6), z0 = z0, cx = px + (x0 + x1) / 2, cy = py + (y0 + y1) / 2 }
        end
    end
    local b = S.box[S.subject]
    if b then
        goal.h, goal.z0, goal.cx, goal.cy = b.h, b.z0, b.cx, b.cy
        -- The first box framed lands at once; later ones (the other subject) are glided to.
        if not S.framed then
            cur.h, cur.z0, cur.cx, cur.cy = b.h, b.z0, b.cx, b.cy
            S.framed = true
        end
    end
    S.loaded = S.box.player ~= nil and (not S.petShown or S.box.pet ~= nil)
end

function S.petPosition()
    local h = S.box.player and S.box.player.h or 2
    return -PET_BACK * h, PET_SIDE * h
end

function S.placePet()
    if not S.pet then return end
    local x, y = S.petPosition()
    method(S.pet, "SetPosition", x, y, 0)
end

local function hasPet()
    return A.plain(A.call(HasPetUI)) and A.plain(A.call(UnitExists, "pet")) and true or false
end
S.hasPet = hasPet

-- A creature's model takes its look from its display: load the pet by its display ID (by the unit
-- only where that's missing). Models can arrive before their textures stream in and stay white, so
-- each is set again a moment later and once more after that.
local function setModels(serial)
    if serial ~= S.serial then return end
    method(S.actor, "SetModelByUnit", "player", S.sheathed ~= false, true, false, true)
    if S.pet and S.petShown then
        local ok = method(S.pet, "SetModelByUnitCreatureDisplayID", "pet")
        if not ok then method(S.pet, "SetModelByUnit", "pet", true, true, false, true) end
    end
end

-- Loads the player and, with a pet out, the pet beside them. Sheathed: the calm, standing look until
-- a weapon is picked.
function S.load()
    S.unit = "player"
    S.loaded, S.framed = false, false
    S.box = {}
    S.sheathed, S.anim, S.held = true, nil, nil
    S.serial = (S.serial or 0) + 1
    if S.kind == "scene" then
        S.petShown = S.pet ~= nil and hasPet()
        if S.pet then method(S.pet, S.petShown and "Show" or "Hide") end
        setModels(S.serial)
        method(S.actor, "SetAnimation", ANIM.stand)
        if S.petShown then
            method(S.pet, "SetYaw", FACE + PET_YAW)
            method(S.pet, "SetAnimation", ANIM.stand)
        end
        local serial = S.serial
        if C_Timer and C_Timer.After then
            for _, delay in ipairs({ 0.6, 2.5 }) do
                C_Timer.After(delay, ns.core.guard(function()
                    setModels(serial)
                    if S.weaponSlot then S.draw(S.weaponSlot) end
                end))
            end
        end
        S.bounds()
    elseif S.frame then
        method(S.frame, "SetUnit", "player")
        method(S.frame, "SetSheathed", true)
    end
end

-- The player's look changed (gear, a form) or the pet came or went: reload, keeping the view.
function S.refresh()
    if not S.unit then return end
    local weapon, subject = S.weaponSlot, S.subject
    S.load()
    if subject == "pet" and not S.petShown then S.focus(nil) end
    if weapon then S.draw(weapon) end
end

-- Weapons ---------------------------------------------------------------------------------------------------

local function link(id)
    return A.plain(A.call(GetInventoryItemLink, "player", id))
end

-- The ready stance for what's in a hand slot: one-hand, two-hand (staves and polearms held long),
-- bow, gun or wand.
function S.stanceFor(id)
    local l = link(id)
    if not l then return ANIM.ready1h end
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local _, _, _, loc, _, _, sub = A.call(instant, l)
    loc, sub = A.plain(loc), A.plain(sub)
    if id == 18 then
        if sub == 3 then return ANIM.rifle end
        if sub == 19 then return ANIM.wand end
        if sub == 16 then return ANIM.ready1h end -- thrown
        return ANIM.bow -- bows and crossbows
    end
    if loc == "INVTYPE_2HWEAPON" then
        return (sub == 6 or sub == 10) and ANIM.ready2hl or ANIM.ready2h
    end
    return ANIM.ready1h
end

-- Draws the weapon in slot `id` (16 main hand, 17 off hand, 18 ranged). A ranged weapon is put in
-- the hand (tried on as the main hand, the off hand cleared) so the character holds the bow or gun;
-- S.sheathe() puts the worn gear back.
function S.draw(id)
    S.weaponSlot = id
    if S.kind ~= "scene" then
        method(S.frame, "SetSheathed", false)
        return
    end
    local actor = S.actor
    if id == 18 then
        local l = link(18)
        if l then
            method(actor, "UndressSlot", 16)
            method(actor, "UndressSlot", 17)
            method(actor, "TryOn", l, "MAINHANDSLOT")
            S.held = true
        end
    elseif S.held then
        method(actor, "Dress")
        S.held = nil
    end
    method(actor, "SetSheathed", false)
    S.sheathed = false
    S.anim = S.stanceFor(id)
    method(actor, "SetAnimation", S.anim)
end

function S.sheathe()
    S.weaponSlot = nil
    if S.kind ~= "scene" then
        method(S.frame, "SetSheathed", true)
        return
    end
    if S.held then
        method(S.actor, "Dress")
        S.held = nil
    end
    if not S.sheathed then method(S.actor, "SetSheathed", true) end
    S.sheathed = true
    if S.anim then method(S.actor, "SetAnimation", ANIM.stand) end
    S.anim = nil
end

-- Views -----------------------------------------------------------------------------------------------------

-- The nearest equivalent of an angle to 0, so turning back never goes the long way round.
local function wrap(a)
    a = a % (2 * PI)
    if a > PI then a = a - 2 * PI end
    return a
end

-- Looks at a piece of gear (a slot name), a view ("pet", "aside"), or the whole character (nil).
-- instant: no easing.
function S.focus(slot, instant)
    local v = S.VIEWS[slot or "full"] or S.VIEWS.full
    if v.subject == "pet" and not S.petShown then v, slot = S.VIEWS.full, nil end
    S.slot = slot
    S.subject = v.subject or "player"
    S.bounds()
    goal.at, goal.span, goal.turn = v.at, v.span, v.turn
    goal.pitch, goal.lift, goal.zoom, goal.side = v.pitch or 0.03, v.lift or 0, 1, v.side or 0
    S.spin = v.spin and true or false
    S.spinAfter = 0.55
    S.dragged = false
    S.offset = wrap(S.offset)
    S.offsetGoal = 0
    if v.weapon then S.draw(v.weapon) else S.sheathe() end
    if instant or not A.motion() then
        for k, val in pairs(goal) do cur[k] = val end
        S.offset = 0
    end
end

-- Dragging turns the character (and stops the spin until the next piece).
function S.turn(dx)
    S.offset = S.offset + dx
    S.offsetGoal = S.offset
    S.dragged = true
end

-- The wheel zooms around whatever the camera looks at.
function S.zoom(delta)
    goal.zoom = math.max(0.45, math.min(1.6, goal.zoom * (delta > 0 and 0.88 or 1 / 0.88)))
    if not A.motion() then cur.zoom = goal.zoom end
end

-- Opening: the camera starts a little further out and lower, then settles.
function S.arrive()
    cur.zoom, cur.at = 1.3, (cur.at or 0.5) - 0.06
    S.offset = -0.5
    if not A.motion() then
        cur.zoom, cur.at, S.offset = goal.zoom, goal.at, 0
    end
end

-- Running ---------------------------------------------------------------------------------------------------

local function approach(a, b, k) return a + (b - a) * k end

-- Where a height on the model lands on the stage: fraction of the stage's height from its middle (up
-- is positive), the model's height as a fraction of the stage's, and its centre across (a fraction of
-- the stage's width from the middle). The backdrop's light and floor follow the model with these.
function S.screen(frac)
    local span = cur.h * cur.span * cur.zoom
    local tz = cur.z0 + cur.h * cur.at - cur.lift * span
    return ((cur.z0 + cur.h * frac) - tz) / span, cur.h / span, cur.side
end

local function aspect()
    local w, h = A.plain(S.frame:GetWidth()), A.plain(S.frame:GetHeight())
    if type(w) ~= "number" or type(h) ~= "number" or w <= 0 or h <= 0 then return 16 / 9 end
    return w / h
end

local function apply()
    if S.kind == "scene" then
        local span = cur.h * cur.span * cur.zoom
        local ratio = aspect()
        local dist = span * ratio * 0.5 / math.tan(FOV * 0.5)
        local tz = cur.z0 + cur.h * cur.at - cur.lift * span
        local p = cur.pitch
        -- Sideways: the camera's right is +Y (it looks down -X with Z up), so moving it right by a
        -- fraction of the visible width moves the model left by as much.
        local y = cur.cy - cur.side * span * ratio
        method(S.frame, "SetCameraPosition", cur.cx + math.cos(p) * dist, y, tz + math.sin(p) * dist)
        method(S.frame, "SetCameraOrientationByYawPitchRoll", CAMERA, p, 0)
        -- Whoever the camera looks at takes the view's turn (and the drag and spin); the other rests.
        local pet = S.subject == "pet"
        method(S.actor, "SetYaw", FACE + (pet and REST.player or cur.turn + S.offset))
        if S.pet and S.petShown then method(S.pet, "SetYaw", FACE + (pet and cur.turn + S.offset or REST.pet)) end
    elseif S.frame then
        method(S.frame, "SetFacing", cur.turn + S.offset)
        -- The PlayerModel only knows "whole body" and "face".
        method(S.frame, "SetPortraitZoom", cur.at > 0.75 and cur.span < 0.5 and 1 or 0)
        method(S.frame, "SetCamDistanceScale", cur.zoom)
    end
end

function S.step(dt)
    if not S.frame then return end
    if not S.loaded and S.kind == "scene" then S.bounds() end
    local k = A.motion() and (1 - math.exp(-dt * 5.5)) or 1
    for key, val in pairs(goal) do cur[key] = approach(cur[key], val, k) end
    local spinning = S.spin and not S.dragged and A.module.db and A.module.db.spin ~= false
    if spinning then
        S.spinAfter = S.spinAfter - dt
        if S.spinAfter <= 0 then
            S.offset = S.offset + dt * SPIN
            S.offsetGoal = S.offset
        else
            S.offset = approach(S.offset, S.offsetGoal, k)
        end
    else
        S.offset = approach(S.offset, S.offsetGoal, k)
    end
    apply()
end
