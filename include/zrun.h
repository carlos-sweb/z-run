#ifndef ZRUN_H
#define ZRUN_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define ZRUN_ABI_VERSION 1u

typedef struct ZRunEngine ZRunEngine;
typedef uint64_t ZRunValue;
typedef void (*ZRunFinalizer)(void *ptr);

typedef ZRunValue (*ZRunNativeFn)(
    ZRunEngine *engine,
    void *user_ctx,
    ZRunValue this_val,
    const ZRunValue *args,
    size_t argc
);

/* Feature bitmask for zrun_create_ex */
#define ZRUN_FEAT_TS     (1u << 0)
#define ZRUN_FEAT_YAML   (1u << 1)
#define ZRUN_FEAT_TOML   (1u << 2)
#define ZRUN_FEAT_CRYPTO (1u << 3)
#define ZRUN_FEAT_ARGS   (1u << 4)
#define ZRUN_FEAT_VOCA   (1u << 5)
#define ZRUN_FEAT_OS     (1u << 6)
#define ZRUN_FEAT_ALL    0x7Fu

/* Lifecycle */
uint32_t zrun_abi_version(void);
ZRunEngine *zrun_create(void);
ZRunEngine *zrun_create_ex(uint32_t features);
void zrun_destroy(ZRunEngine *engine);
int zrun_eval(ZRunEngine *engine, const uint8_t *code_ptr, size_t code_len, bool is_ts);
int zrun_eval_file(ZRunEngine *engine, const uint8_t *path_ptr, size_t path_len);

/* Native functions & globals */
ZRunValue zrun_new_function(
    ZRunEngine *engine,
    const uint8_t *name_ptr,
    size_t name_len,
    uint16_t arity,
    ZRunNativeFn fn_ptr,
    void *user_ctx
);
int zrun_define_global(
    ZRunEngine *engine,
    const uint8_t *name_ptr,
    size_t name_len,
    ZRunValue val
);
int zrun_define_fn(
    ZRunEngine *engine,
    const uint8_t *name_ptr,
    size_t name_len,
    uint16_t arity,
    ZRunNativeFn fn_ptr,
    void *user_ctx
);

/* Immediate values */
ZRunValue zrun_val_undefined(void);
ZRunValue zrun_val_null(void);
ZRunValue zrun_val_bool(bool b);
ZRunValue zrun_val_number(double n);
bool zrun_val_is_number(ZRunValue v);
double zrun_val_as_number(ZRunValue v);
bool zrun_val_is_bool(ZRunValue v);
bool zrun_val_as_bool(ZRunValue v);
bool zrun_val_is_string(ZRunValue v);
bool zrun_val_is_undefined(ZRunValue v);
bool zrun_val_is_null(ZRunValue v);
bool zrun_val_is_object(ZRunValue v);
bool zrun_val_is_array(ZRunValue v);

/* Objects & Arrays (Plugin C-ABI v1) */
ZRunValue zrun_new_object(ZRunEngine *engine);
int zrun_set_prop(ZRunEngine *engine, ZRunValue obj, const uint8_t *key_ptr, size_t key_len, ZRunValue val);
ZRunValue zrun_get_prop(ZRunEngine *engine, ZRunValue obj, const uint8_t *key_ptr, size_t key_len);
ZRunValue zrun_object_keys(ZRunEngine *engine, ZRunValue obj);
ZRunValue zrun_new_array(ZRunEngine *engine);
size_t zrun_array_len(ZRunValue arr);
ZRunValue zrun_array_get(ZRunValue arr, size_t index);
int zrun_array_push(ZRunEngine *engine, ZRunValue arr, ZRunValue val);

/* Opaque external native handles (sqlite3*, CURL*, GtkWidget*, PGconn*, ...) */
ZRunValue zrun_new_external(ZRunEngine *engine, void *ptr, uint32_t type_tag, ZRunFinalizer finalizer);
void *zrun_get_external(ZRunEngine *engine, ZRunValue val, uint32_t type_tag);
void zrun_free_external(ZRunEngine *engine, ZRunValue val, uint32_t type_tag);

/* Strings & zero-copy Uint8Array (GC-safe) */
const uint8_t *zrun_string_slice(ZRunValue v, size_t *out_len);
ZRunValue zrun_new_string(ZRunEngine *engine, const uint8_t *ptr, size_t len);
uint8_t *zrun_uint8array_slice(ZRunEngine *engine, ZRunValue v, size_t *out_len);
ZRunValue zrun_new_uint8array(ZRunEngine *engine, size_t len, uint8_t **out_ptr);

/* Catchable JS exceptions */
ZRunValue zrun_throw_type_error(ZRunEngine *engine, const uint8_t *msg_ptr, size_t msg_len);
ZRunValue zrun_throw_range_error(ZRunEngine *engine, const uint8_t *msg_ptr, size_t msg_len);
ZRunValue zrun_throw_error(ZRunEngine *engine, const uint8_t *msg_ptr, size_t msg_len);

#ifdef __cplusplus
}
#endif

#endif /* ZRUN_H */
