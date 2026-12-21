#include <stdio.h>
#include <string.h>
#include "rime_api.h"
#ifdef STOCK_HOST
static int flow_enabled, flow_loads;
#else
extern int flow_enabled, flow_loads;
#endif
static int check(RimeSessionId s, const char *keys, const char *want) {
    RimeClearComposition(s);
    for (const char *p = keys; *p; ++p) {
        int used = RimeProcessKey(s, *p, 0);
        if (!strcmp(keys, "shanhe")) {
            RIME_STRUCT(RimeContext, step);
            if (RimeGetContext(s, &step)) {
                printf("STEP %c used=%d pos=%d count=%d\n", *p, used, step.composition.cursor_pos, step.menu.num_candidates);
                RimeFreeContext(&step);
            }
        }
    }
    RimeCandidateListIterator it = {0};
    if (RimeCandidateListBegin(s, &it)) {
        if (RimeCandidateListNext(&it)) printf("ITER %s %s\n", keys, it.candidate.text);
        RimeCandidateListEnd(&it);
    }
    RIME_STRUCT(RimeContext, context);
    if (RimeGetContext(s, &context)) {
        printf("STATE %s preedit=%s count=%d english=%d ascii=%d\n", keys,
            context.composition.preedit ? context.composition.preedit : "-", context.menu.num_candidates,
            RimeGetOption(s, "english"), RimeGetOption(s, "ascii_mode"));
        for (int i=0; i<context.menu.num_candidates && i<6; ++i)
            printf("CAND %s %d %s\n",keys,i,context.menu.candidates[i].text);
        RimeFreeContext(&context);
    }
    RimeProcessKey(s, 32, 0);
    RIME_STRUCT(RimeCommit, c);
    if (!RimeGetCommit(s, &c)) {
        printf("NO_COMMIT %s\n", keys);
        return 0;
    }
    printf("COMMIT %s = %s\n", keys, c.text);
    int match = !strcmp(c.text, want);
    RimeFreeCommit(&c);
    return match;
}
int main(int argc, char **argv) {
    if (argc != 4) return 2;
    setbuf(stdout, NULL);
    flow_enabled = !strcmp(argv[3], "on");
    RIME_STRUCT(RimeTraits, t);
    t.shared_data_dir = argv[1];
    t.user_data_dir = argv[2];
    t.app_name = "rime.flowprobe";
    t.distribution_name = "Hamster";
    t.distribution_code_name = "Hamster";
    t.distribution_version = "1";
    t.min_log_level = 0;
    RimeSetup(&t);
    RimeInitialize(&t);
    if (!strcmp(argv[3], "deploy") || !strcmp(argv[3], "stock")) {
        RimeStartMaintenance(True);
        RimeJoinMaintenanceThread();
        if (!strcmp(argv[3], "deploy")) {
            RimeFinalize();
            return 0;
        }
    }
    RimeSessionId s = RimeCreateSession();
    if (!s || !RimeSelectSchema(s, "wanxiang")) return 3;
    RimeSetOption(s, "ascii_mode", False);
    if (!strcmp(argv[3], "stock")) {
        int ok = check(s, "shanhe", "山河");
        printf("CONTROL tiny=%d\n", ok);
        RimeDestroySession(s);
        RimeFinalize();
        return ok ? 0 : 4;
    }
    int mixed = check(s, "bangwocheckyixia", "帮我 check 一下");
    int pure = check(s, "nihao", "你好");
    printf("RESULT mode=%s loaded=%d mixed=%d pure=%d\n", argv[3], flow_loads, mixed, pure);
    RimeDestroySession(s);
    RimeFinalize();
    return 0;
}
