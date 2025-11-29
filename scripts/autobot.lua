-- autobot.lua (NO varargs, NO "...")

local pending = {}
local toRemove = {}
local hitWindow = 0.045

function dbg(msg)
    pcall(function() print("[AUTOBOT] " .. tostring(msg)) end)
end

-- Safe Haxe runner
function run(code)
    local ok, err = pcall(function() runHaxeCode(code) end)
    if not ok then dbg("Haxe error: " .. tostring(err)) end
end

-- Manual fallback scoring
function manualScore(isSustain)
    local addScore = isSustain and 30 or 350
    local addHealth = isSustain and 0.008 or 0.02

    -- Score
    local sc = getProperty("songScore") or 0
    setProperty("songScore", sc + addScore)

    -- Combo
    local c = getProperty("combo") or 0
    setProperty("combo", c + 1)

    -- Health
    local h = getProperty("health") or 1
    setProperty("health", math.min(2, h + addHealth))

    dbg("Manual score applied")
end

function onUpdatePost(elapsed)
    local pos = getSongPosition()
    local len = getProperty("notes.length") or 0

    for i = len - 1, 0, -1 do
        if not pending[i] then
            local must = getPropertyFromGroup("notes", i, "mustPress")
            local hit = getPropertyFromGroup("notes", i, "wasGoodHit")
            local late = getPropertyFromGroup("notes", i, "tooLate")
            if must and not hit and not late then
                local st = getPropertyFromGroup("notes", i, "strumTime")
                if st then
                    local diff = (st - pos) / 1000
                    if math.abs(diff) <= hitWindow then
                        pending[i] = {
                            sustain = getPropertyFromGroup("notes", i, "isSustainNote")
                        }
                        runTimer("autoHit_" .. i, math.max(0, diff), 1)
                        dbg("Scheduled: " .. i)
                    end
                end
            end
        end
    end
end

function onTimerCompleted(tag)
    if string.sub(tag, 1, 8) ~= "autoHit_" then return end

    local idx = tonumber(string.sub(tag, 9))
    if not pending[idx] then return end

    local sustain = pending[idx].sustain

    dbg("Hit note: " .. idx)

    -- Try engine goodNoteHit
    run([[
        var ps = PlayState.instance;
        if(ps != null) {
            var n = ps.notes.members[]] .. idx .. [[];
            if(n != null) {
                var f = Reflect.field(ps, "goodNoteHit");
                if(f != null) Reflect.callMethod(ps, f, [n]);
            }
        }
    ]])

    -- Manual fallback ALWAYS
    manualScore(sustain)

    -- Mark hit
    pcall(function()
        setPropertyFromGroup("notes", idx, "wasGoodHit", true)
    end)

    table.insert(toRemove, idx)
    pending[idx] = nil

    -- Remove safely
    removeNotes()
end

function removeNotes()
    table.sort(toRemove, function(a, b) return a > b end)
    for _, id in ipairs(toRemove) do
        local len = getProperty("notes.length") or 0
        if id >= 0 and id < len then
            pcall(function() removeFromGroup("notes", id) end)
            dbg("Removed: " .. id)
        end
    end
    toRemove = {}
end

