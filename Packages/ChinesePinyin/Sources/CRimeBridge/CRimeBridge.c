#include "CRimeBridge.h"
#include <rime_api.h>
#include <stdlib.h>
#include <string.h>

// All calls, including session ownership, are serialized by PinyinSession on MainActor.
static unsigned sessions;
struct PinyinSnapshot { RimeContext context; };

uintptr_t pinyin_open(const char *data, const char *user) {
    RimeApi *api = rime_get_api();
    if (sessions == 0) {
        RIME_STRUCT(RimeTraits, traits);
        traits.shared_data_dir = data;
        traits.prebuilt_data_dir = data;
        traits.user_data_dir = user;
        traits.app_name = "rime.keigo";
        traits.min_log_level = 3;
        traits.log_dir = "";
        api->setup(&traits);
        api->initialize(&traits);
    }
    uintptr_t session = api->create_session();
    if (!session || !api->select_schema(session, "pinyin_simp")) {
        if (session) api->destroy_session(session);
        if (!sessions) api->finalize();
        return 0;
    }
    sessions++;
    return session;
}

void pinyin_close(uintptr_t session) {
    rime_get_api()->destroy_session(session);
    if (--sessions == 0) rime_get_api()->finalize();
}

bool pinyin_key(uintptr_t session, int key) {
    return rime_get_api()->process_key(session, key, 0);
}

bool pinyin_select(uintptr_t session, int index) {
    return rime_get_api()->select_candidate(session, index);
}

void pinyin_list(uintptr_t session, int limit, PinyinVisitor visit, void *context) {
    RimeCandidateListIterator iter = {0};
    RimeApi *api = rime_get_api();
    if (!api->candidate_list_begin(session, &iter)) return;
    for (int i = 0; i < limit && api->candidate_list_next(&iter); i++) {
        visit(iter.candidate.text, context);
    }
    api->candidate_list_end(&iter);
}

void pinyin_clear(uintptr_t session) {
    rime_get_api()->clear_composition(session);
}

PinyinSnapshot *pinyin_snapshot(uintptr_t session) {
    PinyinSnapshot *snapshot = calloc(1, sizeof(*snapshot));
    if (!snapshot) return NULL;
    RIME_STRUCT_INIT(RimeContext, snapshot->context);
    if (rime_get_api()->get_context(session, &snapshot->context)) return snapshot;
    free(snapshot);
    return NULL;
}

const char *pinyin_preedit(PinyinSnapshot *s) { return s->context.composition.preedit; }
int pinyin_count(PinyinSnapshot *s) { return s->context.menu.num_candidates; }
const char *pinyin_candidate(PinyinSnapshot *s, int i) { return s->context.menu.candidates[i].text; }

void pinyin_free_snapshot(PinyinSnapshot *s) {
    rime_get_api()->free_context(&s->context);
    free(s);
}

char *pinyin_take_commit(uintptr_t session) {
    RIME_STRUCT(RimeCommit, commit);
    if (!rime_get_api()->get_commit(session, &commit)) return NULL;
    char *text = commit.text ? strdup(commit.text) : NULL;
    rime_get_api()->free_commit(&commit);
    return text;
}
