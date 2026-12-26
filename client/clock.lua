-- One clock for everybody: the server's. Each client measures how far its own timer is away from it.
-- Works the same with and without OneSync. No natives in here.
Clock = { offset = 0, ready = false }

local STEP, JUMP = 20, 500
local trip, value       -- the best answer of this round
local used = math.huge  -- the trip behind the offset in use

--- Starts a round of measuring. The old value stays in use until its end.
function Clock.Begin() trip = nil end

--- sent, received: own timer in ms. server: time of the server when it answered.
function Clock.Sample(sent, server, received)
    local took = received - sent
    if took < 0 or took > 10000 or trip and took >= trip then return end -- the shortest trip has the smallest error
    trip, value = took, server + took / 2 - received
    if not Clock.ready then Clock.offset, Clock.ready, used = value, true, trip end
end

--- Takes over the best answer of the round. The truth lies within half a trip around it: as long as the offset in use does so
--- too, it stays, and a shaky connection cannot move it. gently = a show is playing: then small corrections go in small steps
--- and nothing jumps. More than half a second means that a timer was changed or stood still, that is corrected at once.
--- Returns by how many ms the clock was moved.
function Clock.Finish(gently)
    if not trip then return 0 end
    local move = value - Clock.offset
    if math.abs(move) <= trip / 2 and trip >= used then return 0 end
    if gently and math.abs(move) > STEP and math.abs(move) <= JUMP then move = move > 0 and STEP or -STEP else used = trip end
    Clock.offset = Clock.offset + move
    return math.abs(move)
end

function Clock.Now(own) return own + Clock.offset end
