#pragma once
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct PinyinSnapshot PinyinSnapshot;
uintptr_t pinyin_open(const char *data, const char *user);
void pinyin_close(uintptr_t session);
bool pinyin_key(uintptr_t session, int key);
bool pinyin_select(uintptr_t session, int index);
typedef void (*PinyinVisitor)(const char *candidate, void *context);
void pinyin_list(uintptr_t session, int limit, PinyinVisitor visit, void *context);
void pinyin_clear(uintptr_t session);
PinyinSnapshot *pinyin_snapshot(uintptr_t session);
const char *pinyin_preedit(PinyinSnapshot *snapshot);
int pinyin_count(PinyinSnapshot *snapshot);
const char *pinyin_candidate(PinyinSnapshot *snapshot, int index);
void pinyin_free_snapshot(PinyinSnapshot *snapshot);
char *pinyin_take_commit(uintptr_t session);

#ifdef __cplusplus
}
#endif
