-- Isolated diagnostic only. Never packaged with the keyboard.
local M = {}
function M.init(env)
    print("TRACE init")
    env.tr = Component.Translator(env.engine, "translator", "script_translator")
end
function M.func(input, seg, env)
    print("TRACE input", input, seg.start, seg._end, seg:has_tag("abc"))
    local forced = Segment(0, #input)
    forced.tags = Set({"abc"})
    local tr = env.tr:query(input, forced)
    if tr then
        for cand in tr:iter() do print("TRACE native", cand.text) break end
    else
        print("TRACE no native")
    end
    yield(Candidate("diagnostic", seg.start, seg._end, "probe", ""))
end
return M
