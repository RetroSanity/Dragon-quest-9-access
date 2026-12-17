/* The Battle Records cursor is drawn separately from Stella's caption. */
static struct {
    uint32_t owner, cursor, opening;
} records_focus;

/* These are the six summary textures' text inputs, before the shared
 * scratch buffer is reused. Numeric placeholders are copied with the
 * renderer's own values after it applies visibility and rounding. */
static struct {
    uint32_t owner;
    char text[6][512];
    uint32_t numbers[2][6];
} records_summary;

static int records_summary_owner(uint32_t owner) {
    uint32_t offset;
    if (!access_card_observe_ready() ||
        !guest_main_ram_offset(owner, 0xb48u, &offset)) return 0;
    owner = 0x02000000u + offset;
    if (mem_read32(owner + 0xb34u)) return 0; /* First-completion report. */
    if (records_summary.owner != owner) {
        memset(&records_summary, 0, sizeof records_summary);
        records_summary.owner = owner;
    }
    return 1;
}

void access_records_summary_text(uint32_t owner, unsigned part, uint32_t text) {
    uint32_t offset;
    if (part >= 6u || !records_summary_owner(owner)) return;
    const uint8_t *memory = g_main_ram;
    uint32_t limit = MAIN_RAM_SIZE;
    if (!guest_main_ram_offset(text, 1, &offset)) {
        offset = text - g_dtcm_base;
        if (!g_dtcm_enabled || offset >= DTCM_SIZE) return;
        memory = g_dtcm;
        limit = DTCM_SIZE;
    }
    char *out = records_summary.text[part];
    out[0] = 0;
    for (unsigned i = 0; i + 1 < sizeof records_summary.text[part] && i < limit - offset; ++i) {
        out[i] = (char)memory[offset + i];
        if (!out[i]) return;
        out[i + 1] = 0;
    }
}

void access_records_summary_values(uint32_t owner, unsigned section, uint32_t formatter) {
    uint32_t offset;
    const unsigned count = section == 0u ? 6u : 4u;
    if (section >= 2u || !records_summary_owner(owner) ||
        !guest_main_ram_offset(formatter, 0x8b0u + count * 4u, &offset)) return;
    for (unsigned i = 0; i < count; ++i)
        records_summary.numbers[section][i] = mem_read32(0x02000000u + offset + 0x8b0u + i * 4u);
}

static int visible_records_summary(lua_State *lua) {
    const uint32_t owner = (uint32_t)luaL_checkinteger(lua, 1);
    if (!access_card_observe_ready() || !owner || owner != records_summary.owner ||
        owner != records_focus.owner || mem_read32(owner + 0xb08u) ||
        mem_read32(owner + 0xb24u) == 1u || mem_read32(owner + 0xb34u)) return 0;
    const unsigned phase = mem_read8(owner + 0xb10u);
    if (phase < 2u || phase >= 5u) return 0;
    lua_createtable(lua, 8, 0);
    for (int part = 0; part < 6; ++part) {
        lua_pushstring(lua, records_summary.text[part]);
        lua_rawseti(lua, -2, part + 1);
    }
    for (int section = 0; section < 2; ++section) {
        const int count = section == 0 ? 6 : 4;
        lua_createtable(lua, count, 0);
        for (int i = 0; i < count; ++i) {
            lua_pushinteger(lua, records_summary.numbers[section][i]);
            lua_rawseti(lua, -2, i + 1);
        }
        lua_rawseti(lua, -2, section + 7);
    }
    return 1;
}

void access_records_retire(uint32_t owner) {
    uint32_t offset;
    if (!guest_main_ram_offset(owner, 0xb48u, &offset)) return;
    owner = 0x02000000u + offset;
    if (records_focus.owner == owner) records_focus.owner = 0;
    if (records_summary.owner == owner) records_summary.owner = 0;
}

void access_records_focus(uint32_t owner, uint32_t cursor) {
    uint32_t offset;
    if (!access_card_observe_ready() ||
        !guest_main_ram_offset(owner, 0xb48u, &offset)) return;
    owner = 0x02000000u + offset;
    if (records_focus.owner != owner) ++records_focus.opening;
    records_focus.owner = owner;
    records_focus.cursor = cursor;
}

static int visible_records_focus(lua_State *lua) {
    if (!access_card_observe_ready() || !records_focus.owner) return 0;
    /* A missed draw is not a close. The native mode retires the root
     * cursor when entering a child panel or closing the records book. */
    const unsigned phase = mem_read8(records_focus.owner + 0xb10u);
    if (phase < 2 || phase >= 5) {
        records_focus.owner = 0;
        return 0;
    }
    lua_pushinteger(lua, records_focus.owner);
    lua_pushinteger(lua, records_focus.cursor);
    lua_pushinteger(lua, records_focus.opening);
    return 3;
}
