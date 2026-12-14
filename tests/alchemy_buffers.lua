local mod = os.getenv("DQ9_TEST_MOD") or "mod"
local ram, strings, speech = {}, {}, {}
local function val(a) return ram[a] or 0 end
local function valid(a,n) return a >= 0x02000000 and a+n <= 0x02400000 and a or nil end
local owner, layout, task, record, widgets = 0x02200000, 0x02208000, 0x02209000, 0x02210000, 0x02214000
local card, book, enabled = owner+0xAE4, true, true
local names = {[0]="Use a recipe",[1]="Try your luck",[2]="Leave",[3]="Yes",[4]="No"}
local reader = dofile(mod.."/dq9-access-alchemy.lua")({
	u8=val,u16=val,u32=val,inram=valid,guest_pointer=valid,clean=function(s) return s end,
	cstring=function(a) return strings[a] or "" end, recipe_list=function() return book end,
	recipe_card=function() return owner end, vocations={[1]="Warrior"}, vocation_mask=function() return 1 end,
	window=function() return true end,layout_box=function(_,_,i) return names[i] end,
	queue=function(s) speech[#speech+1]=s end,enabled=function() return enabled end,
})
ram[card+0x4C],ram[card+0x770],ram[card+0x79B],ram[card+0x774] = record,123,2,0x1000
ram[record+0x18],ram[record+4],strings[record+0x200] = 123,record+0x200,"Test blade"
ram[card+0x784],strings[record+0x300],ram[card+0x799] = record+0x300,"Test ore",1
ram[card+0x790],ram[card+0x793],ram[card+0x796] = 3,2,1
local key,rows,owns = reader:current()
assert(owns and rows[1]=="Test blade" and rows[3]=="Not made yet.")
assert(table.concat(rows,"|"):find("Test ore, need 3, stock 2, equipped 1, short by 1",1,true))
ram[card+0x770]=99
local _, stale = reader:current()
assert(not stale)
ram[card+0x770],ram[card+0x79B],ram[card+0x774],strings[card+0x630]=123,0,0,"An example description."
local new_key, hidden = reader:current()
assert(new_key~=key and hidden[4]=="An example description." and hidden[#hidden]=="Recipe hidden.")
book=false
ram[0x02109DA4],ram[0x02109DB0],ram[0x021D83EC],ram[task+0x14] = 3,6,task,layout
ram[layout+4],ram[layout+8],ram[layout+0x36] = widgets,5,2
for i,id in ipairs({2,3,4,34,35}) do ram[widgets+(i-1)*0x30+4]=id end
local messages=0x02213000
ram[task+0x158],ram[task+0x15C],ram[messages+4],ram[messages+8],ram[messages+12] = 2,messages,messages+0x100,3,messages+0x200
strings[messages+0x100],strings[messages+0x200] = "How will you be conducting your test alchemy?", "Add the ingredients and get cooking?"
ram[task+0x38F]=1
reader:observe()
assert(reader:owns_prompt() and speech[1]==strings[messages+0x100] and #speech==1)
ram[task+0x38F],ram[task+0x390],ram[task+0x36E]=4,1,2
reader:observe()
assert(speech[2]=="Use a recipe, 1 of 3" and #speech==2)
ram[layout+0x36]=3
reader:observe()
assert(speech[3]=="Try your luck, 2 of 3")
ram[task+0x38F],ram[task+0x390],ram[task+0x36E],ram[task+0x36C]=10,3,7,34
reader:observe()
assert(speech[4]==strings[messages+0x200] and speech[5]=="Yes, 1 of 2")
ram[task+0x36C]=35
reader:observe()
reader:observe()
assert(#speech==6 and speech[6]=="No, 2 of 2")
enabled=false
reader:observe()
assert(not reader:owns_prompt())
print("PASS Alchemy caption ordering, entry and arrow focus, selected card, recipe toggle and counts")
