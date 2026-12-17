/* A field offer's draw text is consumed before the renderer reuses its buffer. */
static struct {
    uint32_t card;
    uint16_t selection;
    char body[0x960];
} quest_offer;

void access_quest_offer_retire(uint32_t card) {
    uint32_t offset;
    if (guest_main_ram_offset(card, 0xdcu, &offset) &&
        quest_offer.card == 0x02000000u + offset) quest_offer.card = 0;
}

void access_quest_offer_text(uint32_t card, uint32_t source) {
    uint32_t offset, renderer, text, owned;
    if (!access_card_observe_ready() ||
        !guest_main_ram_offset(card, 0xdcu, &offset) ||
        !guest_main_ram_offset(mem_read32(0x0210781cu), 0x1e24u, &renderer)) return;
    renderer += 0x02000000u;
    if (mem_read32(renderer + 0x98cu) != 1u ||
        !guest_main_ram_offset(mem_read32(renderer + 0x8cu), 0xdcu, &owned) || owned != offset) return;
    card = 0x02000000u + offset;
    const unsigned selection = mem_read16(card + 0xd2u);
    if (selection == 9999u || !(selection & 0xffu) || (selection & 0xffu) > 184u) return;
    const uint8_t *memory = g_main_ram;
    uint32_t limit = MAIN_RAM_SIZE;
    if (!guest_main_ram_offset(source, 1u, &text)) {
        text = source - g_dtcm_base;
        if (!g_dtcm_enabled || text >= DTCM_SIZE) return;
        memory = g_dtcm;
        limit = DTCM_SIZE;
    }
    quest_offer.card = card;
    quest_offer.selection = (uint16_t)selection;
    quest_offer.body[0] = 0;
    for (unsigned i = 0; i + 1 < sizeof quest_offer.body && i < limit - text; ++i) {
        quest_offer.body[i] = (char)memory[text + i];
        if (!quest_offer.body[i]) return;
        quest_offer.body[i + 1] = 0;
    }
}

static int visible_quest_offer(lua_State *lua) {
    const uint32_t card = (uint32_t)luaL_checkinteger(lua, 1);
    const int selection = (int)luaL_checkinteger(lua, 2);
    if (!access_card_observe_ready() || !card || card != quest_offer.card ||
        selection != quest_offer.selection || mem_read16(card + 0xd2u) != selection ||
        !quest_offer.body[0]) return 0;
    lua_pushstring(lua, quest_offer.body);
    return 1;
}
