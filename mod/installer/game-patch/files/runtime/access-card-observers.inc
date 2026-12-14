/* Access-only observation of a UI producer. The local translator owns game code. */
#include "cpu.h"

static int guest_main_ram_offset(uint32_t address, uint32_t size, uint32_t *offset) {
    if (address >> 24 != 2 || (g_dtcm_enabled && address - g_dtcm_base < DTCM_SIZE))
        return 0;
    *offset = address & (MAIN_RAM_SIZE - 1);
    return size <= MAIN_RAM_SIZE && *offset <= MAIN_RAM_SIZE - size;
}

static int access_card_observe_ready(void) {
    const unsigned depth = mem_read8(0x02109da4u);
    return g_access_on && depth >= 1u && depth <= 8u;
}

static struct {
    uint32_t selector, foreground, alternate;
} alchemy_screen;

void access_alchemy_card_retire(uint32_t owner) {
    uint32_t offset;
    if (guest_main_ram_offset(owner, 0x1280u, &offset) && alchemy_screen.selector == 0x02000000u + offset)
        alchemy_screen.selector = 0;
}

void access_alchemy_screen(uint32_t task) {
    uint32_t task_offset, selector, layout, alternate;
    if (!g_access_on || !access_card_observe_ready() ||
        !guest_main_ram_offset(task, 0x18u, &task_offset)) return;
    uint32_t owner = mem_read32(task + 0x10u);
    if (!guest_main_ram_offset(owner, 0x1280u, &selector) ||
        !guest_main_ram_offset(mem_read32(task + 0x14u), 0x40u, &layout)) return;
    alchemy_screen.selector = 0x02000000u + selector;
    alchemy_screen.foreground = 0x02000004u + layout;
    alchemy_screen.alternate = guest_main_ram_offset(mem_read32(owner + 0x1d4u), 0x40u, &alternate)
        ? 0x02000004u + alternate : 0;
}

static int visible_alchemy_card(lua_State *lua) {
    if (!access_card_observe_ready()) {
        alchemy_screen.selector = 0;
        return 0;
    }
    uint32_t layout;
    /* The foreground layout identifies the screen even when its selector
     * changes mode or leaves the already composed card on display. */
    if (!alchemy_screen.selector || !guest_main_ram_offset(mem_read32(0x02108ee4u), 0x3cu, &layout))
        return 0;
    layout += 0x02000000u;
    if (layout != alchemy_screen.foreground && layout != alchemy_screen.alternate) return 0;
    lua_pushinteger(lua, alchemy_screen.selector);
    return 1;
}

static struct {
    uint32_t card, record, usable;
} item_vocations;

void access_item_card_vocations(uint32_t card, uint32_t visible, uint32_t disabled) {
    uint32_t offset, source, record_offset;
    if (!g_access_on || !access_card_observe_ready() ||
        !guest_main_ram_offset(card, 0x79cu, &offset)) return;
    const uint32_t record = mem_read32(card + 0x4cu);
    if (!guest_main_ram_offset(record, 0x20u, &record_offset)) return;
    if (!(g_dtcm_enabled && visible - g_dtcm_base <= DTCM_SIZE - 13u) &&
        !guest_main_ram_offset(visible, 13u, &source)) return;
    uint32_t mask = 0;
    for (unsigned job = 1; job <= 12; ++job) {
        if (mem_read8(visible + job)) mask |= 1u << (job - 1);
    }
    item_vocations.card = 0x02000000u + offset;
    item_vocations.record = record;
    item_vocations.usable = mask & ~disabled;
}

static int visible_recipe_vocations(lua_State *lua) {
    const uint32_t card = (uint32_t)luaL_checkinteger(lua, 1);
    const uint32_t record = (uint32_t)luaL_checkinteger(lua, 2);
    uint32_t offset;
    if (!access_card_observe_ready() || !alchemy_screen.selector ||
        card != alchemy_screen.selector + 0xae4u || card != item_vocations.card ||
        !guest_main_ram_offset(item_vocations.record, 0x20u, &offset) || record != 0x02000000u + offset) return 0;
    lua_pushinteger(lua, item_vocations.usable);
    return 1;
}
