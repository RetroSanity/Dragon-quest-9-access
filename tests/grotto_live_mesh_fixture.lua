local mod = os.getenv("DQ9_TEST_MOD") or "mod"
local grotto = dofile(mod .. "/dq9-access-grotto.lua")
local ram = {}
local function write(address, bytes)
  for i = 1, #bytes do ram[address + i - 1] = bytes:byte(i) end
end
local function word(address, value)
  write(address, string.pack("<I4", value))
end
local function read(address, size)
  local bytes = {}
  for i = 0, size - 1 do
    local byte = ram[address + i]
    if not byte then return end
    bytes[i + 1] = byte
  end
  return string.char(table.unpack(bytes))
end

local cols = {0x9100, 0x9200, 0x9400, 0x9800, 0xa000}
for i = 1, 4 do word(cols[i] + 0x54, cols[i + 1]) end
local placement, collider, link, object, shape = 0x4500, 0x4600, 0x4700, 0x4800, 0x4900
word(cols[2] + 0x44, placement)
word(cols[5] + 0x44, placement)
word(placement + 0x2c, collider)
word(collider + 0x24, link)
word(collider + 0x28, 0)
write(collider + 2, string.pack("<I2", 0))
word(link + 4, object)
word(object, shape)
local face = string.pack("<i2i2i2i2i2i2i2i2i2i2i2i2I4", 0, 0, 0, 16, 0, 0, 0, 0, 16, 0, 4096, 0, 2)
write(shape, string.pack("<I4I4c12I4c12I4", 2, 0, "", 1, "", 40) .. face)

local tile, offset = 0x2000, 17
word(tile + offset * 0x48, cols[2])
local tx, tz = 32768, 32768
write(tile + offset * 0x48 + 0x38, string.pack("<i4i4i4i4", 6433, tx, 0, tz))
local tiles = string.rep("\1", offset) .. "\4" .. string.rep("\1", 255 - offset)
local stairs = string.pack("<i4i4i4i4", tx, 4096, tz, 0)
local checkpoints = 0
local function run()
  return grotto.live_floor_bake(tiles, 8, 8, tile, cols[1], stairs, read, function()
    checkpoints = checkpoints + 1
  end)
end
local unrotated = face:sub(1, 18) .. face:sub(21, 22) .. face:sub(25, 28)
local rotated = string.pack("<i2i2i2i2i2i2i2i2i2i2I4", 0, 0, 0, 0, 0, -16, 16, 0, 0, 4096, 2)
assert(run() == string.pack("<I2I2i4i4i4", 0x8000, 1, tx, 0, tz) .. rotated
  .. string.pack("<I2I2i4i4i4", 0xc000, 1, tx, 0, tz) .. unrotated)
assert(checkpoints > 0)
write(collider + 2, string.pack("<I2", 4))
assert(not run(), "a disabled native collider cannot qualify a route")
write(collider + 2, string.pack("<I2", 0))
word(shape + 20, 513)
assert(not run(), "a malformed resource must not extend the memory read")
print("Live grotto snapshot passed native placement, rotated faces, supplemental stair, and invalid resource checks.")

-- Boss rooms read the map catalogue in a normal Access install.
DIR = mod .. "/"
NAV_FILE = DIR .. "dq9-access-maps.bin"
function nav_checkpoint() end
dofile(DIR .. "dq9-access-nav.lua")
for theme = 1, 5 do
  local arena = assert(nav_build(("Z0%dA9900"):format(theme)))
  assert(arena.nfloors > 0 and arena.directed_walls and not arena.grotto_tiles)
end
print("All five fixed boss arenas work with the ordinary map catalogue.")
