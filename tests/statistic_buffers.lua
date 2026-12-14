local root = os.getenv("DQ9_TEST_MOD") or "mod"
local ram, strings = {}, {}
local function value(address) return ram[address] or 0 end
local function valid(address, size) return address >= 0x02000000 and address + size <= 0x02400000 end
local function str(address) return strings[address] or "" end
local function clean(s) return s end
local function record(address) return strings[address] and {name = strings[address]} end
local actors, records, vitals = 0x02220000, 0x02230000, 0x02240000
local field, task, vm, head = 0x02200000, 0x02208000, 0x02209000, 0x02210000
local status, classes = 0x021707E8, 0x02170854
ram[0x021D82E4], ram[field+0x3B4C] = field, task
ram[task], ram[task+2], ram[task+8], ram[task+0x30] = 0x2D, 1, 2, 0x021633AC
ram[0x021D83F4], ram[vm+0x118] = vm, head
ram[status+1], ram[status+7], ram[status+8], ram[status+2] = 1, 100, 1, 5
ram[classes+4], ram[classes+8] = 5, 4
local function widget(index, class, id, data)
	local address = head + index * 0x100
	ram[address+4], ram[address+6] = class, id
	if class == 15 then ram[address+0x2C], ram[address+0x30] = data, 3 end
	if class == 8 then
		ram[address+0x20], ram[address+0x34] = address+0x60, 3
		strings[address+0x60] = data
	end
	return address
end
local a, b, c, d = widget(0,6,3), widget(1,8,15,"Thief"), widget(2,15,93,11), widget(3,15,89,5)
ram[a+0x18], ram[b+0x18], ram[c+0x18] = b,c,d
for i = 0,3 do
	local actor, member, values = actors + i*0x200, records+i*0x1000, vitals+i*0x100
	ram[0x020F33E0+4*i], ram[actor], ram[actor+0x150], ram[actor+0x134] = actor, 0x100, member, values
	ram[member+0x950], ram[member+0x176], ram[member+0x174] = 5, 43+i, 11
	ram[values+0x32], strings[member+0x3C] = 60+i, "Member " .. i
end
local reader=dofile(root.."/dq9-access-attributes.lua")({
	u8=value,u16=value,u32=value,inram=valid,cstring=str,
	clean=clean,item_name=function() end,vocations={[4]="Martial Artist",[5]="Thief"},
	record=record,checkpoint=function() end,resume=coroutine.resume,
})
local spoken, masked
local function say(line) spoken=line end
local review=dofile(root.."/dq9-access-details.lua")(say)
local source=dofile(root.."/dq9-access-statistics.lua")(reader,{enabled=function() return true end,say=say})
review.sources[1]=source
local function key(detail, dir, held)
	masked=false
	review:input(detail,dir and {[dir]=true} or {},held,function() masked=true end)
end
review:observe(1)
key(true)
assert(spoken=="Member 0. Attributes")
for _=1,3 do key(false,"Down") end
assert(spoken:find("Max. MP: 60",1,true) and masked)
for i=1,4 do
	ram[status],ram[status+0x1C]=1,i%4
	review:observe(i*2,"y")
	spoken=nil
	key(false,"Down")
	assert(not spoken and masked,"Previous rows escaped during Y redraw")
	ram[status]=0
	review:observe(i*2+1)
	assert(spoken=="Member " .. i%4 .. ". Attributes")
	for _=1,3 do key(false,"Down") end
	assert(spoken:find("Max. MP: "..60+i%4,1,true))
end
ram[status+8]=2
review:observe(10)
key(false,"Down")
assert(spoken:find("Vocation: Martial Artist",1,true))
for _=1,2 do key(false,"Down") end
assert(spoken:find("Max. MP: 5",1,true),"Alternate vocation must retain the displayed preview")
review:observe(11,"b")
assert(source:owns())
key(false,"Up",true)
assert(masked)
print("PASS Attributes active/preview values, four-member Y wrap, release and stale-redraw guards")
