/* Pin to the Lua sources matching Hamster's embedded interpreter. */
#define luaL_openlibs flow_standard_libraries
#include "linit.c"
#undef luaL_openlibs
extern int luaopen_rime_mixed_split(lua_State *);
#ifdef FLOW_PROBE
int flow_enabled, flow_loads;
void flow_reset(int enabled) { flow_enabled = enabled; flow_loads = 0; }
int flow_count(void) { return flow_loads; }
static int counted(lua_State *L) {
    int n = luaopen_rime_mixed_split(L);
    if (n == 1 && lua_isfunction(L, -1)) ++flow_loads;
    return n;
}
#endif
void luaL_openlibs(lua_State *L) {
    flow_standard_libraries(L);
#ifdef FLOW_PROBE
    if (flow_enabled) lua_register(L, "rime_flow_loader", counted);
#else
    lua_register(L, "rime_flow_loader", luaopen_rime_mixed_split);
#endif
}
