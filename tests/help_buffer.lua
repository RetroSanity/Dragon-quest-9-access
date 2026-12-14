local mod = os.getenv("DQ9_TEST_MOD") or "mod"
local review_lines = {"Access help", "A test key", "A second test key"}
local spoke
local review = dofile(mod.."/dq9-access-details.lua")(function(line) spoke=line end)
local help = {current = function() return "help", review_lines, true end}
local masked
local function mask() masked=true end
review:toggle(help,"Help closed.")
assert(spoke=="Access help")
review:input(false,{Down=true},true,mask)
assert(masked and spoke=="A test key, 2 of 3")
review:input(false,{Right=true},true,mask)
assert(spoke=="A second test key, 3 of 3")
review:input(false,{Left=true},true,mask)
assert(spoke=="Access help, 1 of 3")
review:toggle(help,"Help closed.")
assert(spoke=="Help closed.")
masked=false
review:input(false,{},true,mask)
assert(masked)
review:input(false,{},false,mask)
masked=false
assert(not review:input(false,{Up=true},true,mask) and not masked)
review:toggle(help,"Help closed.")
review:input(true,{},false,mask)
assert(spoke=="Help closed.")
print("PASS Open Help, line review, first/last jumps, K and I close, and release held directions")

-- Exercise the K guard and D-pad mapping wired into the upstream entry point.
local file = assert(io.open(mod.."/dq9-access.lua","rb"))
local source = file:read("a"):gsub("\r","")
file:close()
local start = assert(source:find("ACCESS_DETAILS = dofile(",1,true))
local stop = assert(source:find("-- with Ctrl through the categories",start,true))
local env = setmetatable({
	DIR = mod.."/", HELP_LINES = review_lines, KEYS = {info="I",help="K"},
	kb_ctrl=false,kb_shift=false,gk={on=false},DPAD={up={},down={},left={},right={}},
	keys_prev={},pad_edge=function() return false end,
	say=function(text) spoke=text end, joypad={set=function() masked=true end},
}, {__index=_G})
assert(load(source:sub(start,stop-1),"upstream Help key handler","t",env))()
assert(env.access_detail_input({K=true}) and spoke=="Access help")
assert(env.access_detail_input({Down=true}) and spoke=="A test key, 2 of 3")
assert(env.access_detail_input({K=true}) and spoke=="Help closed.")
env.gk.on=true
spoke=nil
assert(not env.access_detail_input({K=true}) and not spoke)
print("PASS Upstream Help binding and text entry guard")
