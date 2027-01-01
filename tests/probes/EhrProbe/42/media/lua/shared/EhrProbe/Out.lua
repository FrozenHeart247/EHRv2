-- Output of the probes. tools/probe.mjs reads these lines from the game's log:
--
--   [EHRPROBE] server RESULT PASS p1.once | details       a check (PASS, FAIL or INFO)
--   [EHRPROBE] server HOST save quiet                     a request to the launcher
--   [EHRPROBE] server anything else                       a note

local Out = {}

local function side()
    if isServer() then
        return "server"
    end
    return isClient() and "client" or "single"
end

function Out.note(text, ...)
    print("[EHRPROBE] " .. side() .. " " .. (select("#", ...) > 0 and string.format(text, ...) or text))
end

function Out.check(name, passed, text, ...)
    Out.note("RESULT %s %s | %s", passed and "PASS" or "FAIL", name, string.format(text or "", ...))
    return passed
end

function Out.info(name, text, ...)
    Out.note("RESULT INFO %s | %s", name, string.format(text, ...))
end

function Out.host(request)
    Out.note("HOST " .. request)
end

-- key=value lines of mod_storage/ehrprobe/run.txt, written by the launcher.
function Out.config()
    local config = {}
    local reader = getModStorage():reader("run.txt")
    if not reader then
        return config
    end
    local line = reader:readLine()
    while line do
        local key, value = string.match(line, "^([%w_]+)=(.*)$")
        if key then
            config[key] = value
        end
        line = reader:readLine()
    end
    reader:close()
    return config
end

return Out
