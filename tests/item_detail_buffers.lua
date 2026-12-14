local mod = os.getenv("DQ9_TEST_MOD") or "mod"
local words, strings, frame = {}, {}, 1
local function value(addr) return words[addr] or 0 end
local function ptr(addr, size) return addr >= 0x02000000 and addr+size <= 0x02400000 and addr or nil end
local reader = dofile(mod.."/dq9-access-item-details.lua")({
	u8=value,u16=value,u32=value,clean=function(s) return s end,
	guest_pointer=ptr,inram=ptr,cstring=function(a) return strings[a] or "" end,
	enabled=function() return true end,equipment=function() return false end,
	frame=function() return frame end,
	sources=function() return {2,"Synthetic coast",4,"Synthetic test monster"} end,
	rarity=function(id) assert(id==42) return 1 end,
})
local owner, record = 0x02200000, 0x02210000
local card = owner+0x50
words[0x021D83AC], words[0x02109DA4] = owner, 2
words[owner+0x1BB8], words[owner+0x1BC0], words[owner+0x1C22] = 5, 1, 42
words[card+0x776], words[card+0x770], words[card+0x772], words[card+0x4C] = 1,42,42,record
words[record+0x18], words[record+4] = 42,record+0x80
strings[record+0x80], strings[card+0x630] = "Test medicine", "Heals test wounds."
words[card+0xD4], words[card+0xE0] = 0x02211000, 2
words[0x02211000], words[0x02211016], words[0x02211018], words[0x0221102E] = 5,1,6,1
words[record+0x1A], words[record+0x1C] = 12,0xffff
local _, rows = reader:current()
assert(table.concat(rows,"|") == "Test medicine|Heals test wounds.|Rarity, 1 star|Buy price, 24 gold|Sell price, 12 gold|Found in, Synthetic coast|Dropped by, Synthetic test monster")
words[owner+0x1C22] = 43
local _, pending, owns = reader:current()
assert(owns and not pending,"A stale card must never publish the previous item")
words[owner+0x1BB8] = 1
reader:publish("shop","selection:3",{"Test axe","Character comparison","Actor, Attack up 3, 5 to 8"},frame)
local spoken
local review = dofile(mod.."/dq9-access-details.lua")(function(line) spoken=line end)
review.sources[1]=reader
reader.read_at=frame
assert(review:input(true,{},false,function() end) and spoken=="Test axe")
frame=frame+1
review:observe(frame)
reader:publish("shop","selection:3",{"Test axe","Character comparison","Actor, Attack up 3, 5 to 8"},frame)
reader.read_at=frame
review:input(false,{Down=true},true,function() end)
assert(spoken=="Character comparison, 2 of 3")
frame=frame+1
review:observe(frame)
reader:publish("shop","selection:3",{"Test axe","Character comparison","Actor, Attack up 3, 5 to 8"},frame)
reader.read_at=frame
review:input(false,{Down=true},true,function() end)
assert(spoken=="Actor, Attack up 3, 5 to 8, 3 of 3")
print("PASS Item card identity, loading guard, description, prices, source labels, and ordered comparison review")
