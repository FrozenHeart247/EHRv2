-- What a character has done in the world: taken a pill, looked at themselves. Timed actions and items report it where
-- they are carried out, which is the side that owns the state.
--
--   Deeds.tell(player, "take", { item = "Base.Antibiotics", portion = 1 })
--   Deeds.listen(handler)            handler(player, deed, args); Server/Runtime is the only listener
--
-- On a multiplayer client nobody listens.

local Deeds = {}

local listener = nil

function Deeds.listen(handler)
    listener = handler
end

function Deeds.tell(player, deed, args)
    if listener then
        listener(player, deed, args)
    end
end

return Deeds
