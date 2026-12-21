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

/* Eval flags for zrun_eval_ex */
#define ZRUN_EVAL_TS            (1u << 0)
#define ZRUN_EVAL_PRINT         (1u << 1)
#define ZRUN_EVAL_TS_STRIP_ONLY (1u << 2)

/* File flags for zrun_eval_file_ex */
#define ZRUN_FILE_FORCE_MODULE  (1u << 0)
#define ZRUN_FILE_FORCE_SCRIPT  (1u << 1)
#define ZRUN_FILE_FORCE_TS      (1u << 2)
#define ZRUN_FILE_TS_STRIP_ONLY (1u << 3)

/* Well-known symbol IDs for zrun_set_well_known_symbol (ECMA-262 / ES2025) */
#define ZRUN_SYM_ITERATOR             ((uint8_t)0u)
#define ZRUN_SYM_ASYNC_ITERATOR       ((uint8_t)1u)
#define ZRUN_SYM_HAS_INSTANCE         ((uint8_t)2u)
#define ZRUN_SYM_TO_PRIMITIVE         ((uint8_t)3u)
#define ZRUN_SYM_TO_STRING_TAG        ((uint8_t)4u)
#define ZRUN_SYM_SPECIES              ((uint8_t)5u)
#define ZRUN_SYM_IS_CONCAT_SPREADABLE ((uint8_t)6u)
#define ZRUN_SYM_MATCH                ((uint8_t)7u)
#define ZRUN_SYM_MATCH_ALL            ((uint8_t)8u)
#define ZRUN_SYM_REPLACE              ((uint8_t)9u)
#define ZRUN_SYM_SEARCH               ((uint8_t)10u)
#define ZRUN_SYM_SPLIT                ((uint8_t)11u)
#define ZRUN_SYM_UNSCOPABLES          ((uint8_t)12u)
#define ZRUN_SYM_DISPOSE              ((uint8_t)13u)
#define ZRUN_SYM_ASYNC_DISPOSE        ((uint8_t)14u)

/* Lifecycle & CLI runner */
uint32_t zrun_abi_version(void);
ZRunEngine *zrun_create(void);
ZRunEngine *zrun_create_ex(uint32_t features);
void zrun_destroy(ZRunEngine *engine);
int zrun_set_script_args(ZRunEngine *engine, const uint8_t *const *argv_ptrs, const size_t *argv_lens, size_t argc);
void zrun_set_engine_mode(ZRunEngine *engine, uint8_t mode);
void zrun_set_disasm(ZRunEngine *engine, bool enabled);
void zrun_set_console_colors(ZRunEngine *engine, bool stdout_color, bool stderr_color);
void zrun_set_ts_options(ZRunEngine *engine, bool force_ts, bool strip_only);
int zrun_eval_preload(ZRunEngine *engine, const uint8_t *path_ptr, size_t path_len);
int zrun_eval_ex(ZRunEngine *engine, const uint8_t *code_ptr, size_t code_len, uint32_t flags);
int zrun_eval(ZRunEngine *engine, const uint8_t *code_ptr, size_t code_len, bool is_ts);
int zrun_eval_file_ex(ZRunEngine *engine, const uint8_t *path_ptr, size_t path_len, uint32_t flags);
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
ZRunValue zrun_new_constructor(
    ZRunEngine *engine,
    const uint8_t *name_ptr,
    size_t name_len,
    uint16_t arity,
    ZRunNativeFn fn_ptr,
    void *user_ctx
);
ZRunValue zrun_function_prototype(ZRunEngine *engine, ZRunValue fn_val);
int zrun_set_prototype(ZRunEngine *engine, ZRunValue obj, ZRunValue proto);
ZRunValue zrun_get_global(ZRunEngine *engine, const uint8_t *name_ptr, size_t name_len);
ZRunValue zrun_call(ZRunEngine *engine, ZRunValue fn_val, ZRunValue this_val, const ZRunValue *args, size_t argc);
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
bool zrun_val_is_function(ZRunValue v);
bool zrun_val_is_regex(ZRunValue v);
bool zrun_val_is_bigint(ZRunValue v);
ZRunValue zrun_new_bigint_i64(ZRunEngine *engine, int64_t v);
ZRunValue zrun_new_bigint_u64(ZRunEngine *engine, uint64_t v);
bool zrun_bigint_as_i64(ZRunValue v, int64_t *out);
bool zrun_bigint_as_u64(ZRunValue v, uint64_t *out);
const uint8_t *zrun_regex_source(ZRunEngine *engine, ZRunValue v, size_t *out_len);
ZRunValue zrun_to_string(ZRunEngine *engine, ZRunValue v);
double zrun_to_number(ZRunEngine *engine, ZRunValue v);
bool zrun_to_bool(ZRunValue v);
bool zrun_has_exception(ZRunEngine *engine);

/* Objects & Arrays (Plugin C-ABI v1) */
ZRunValue zrun_new_object(ZRunEngine *engine);
ZRunValue zrun_new_object_with_props(
    ZRunEngine *engine,
    const uint8_t *const *key_ptrs,
    const size_t *key_lens,
    const ZRunValue *vals,
    size_t count
);
int zrun_set_prop(ZRunEngine *engine, ZRunValue obj, const uint8_t *key_ptr, size_t key_len, ZRunValue val);
bool zrun_set_well_known_symbol(ZRunEngine *engine, ZRunValue target, uint8_t sym_id, ZRunValue val);
ZRunValue zrun_get_prop(ZRunEngine *engine, ZRunValue obj, const uint8_t *key_ptr, size_t key_len);
ZRunValue zrun_object_keys(ZRunEngine *engine, ZRunValue obj);
ZRunValue zrun_new_array(ZRunEngine *engine);
ZRunValue zrun_new_array_with_elems(ZRunEngine *engine, const ZRunValue *vals, size_t count);
size_t zrun_array_len(ZRunValue arr);
ZRunValue zrun_array_get(ZRunValue arr, size_t index);
int zrun_array_push(ZRunEngine *engine, ZRunValue arr, ZRunValue val);

/* Opaque external native handles (sqlite3*, CURL*, GtkWidget*, PGconn*, ...).
 * Handles use freelist slot recycling with generation-based anti-ABA protection
 * and automatic finalization when unreachable (refcount -> 0 or GC sweep).
 * Contract: `finalizer` must only release the native resource `ptr` and must
 * NOT re-enter the JS interpreter (e.g. during GC sweep or teardown). */
ZRunValue zrun_new_external(ZRunEngine *engine, void *ptr, uint32_t type_tag, ZRunFinalizer finalizer);
void *zrun_get_external(ZRunEngine *engine, ZRunValue val, uint32_t type_tag);
void zrun_free_external(ZRunEngine *engine, ZRunValue val, uint32_t type_tag);

/* Strings & zero-copy Uint8Array (GC-safe) */
const uint8_t *zrun_string_slice(ZRunValue v, size_t *out_len);
ZRunValue zrun_new_string(ZRunEngine *engine, const uint8_t *ptr, size_t len);
uint8_t *zrun_uint8array_slice(ZRunEngine *engine, ZRunValue v, size_t *out_len);
ZRunValue zrun_new_uint8array(ZRunEngine *engine, size_t len, uint8_t **out_ptr);

/* Error kinds for zrun_new_typed_error */
#define ZRUN_ERR_GENERIC 0u
#define ZRUN_ERR_TYPE    1u
#define ZRUN_ERR_RANGE   2u
#define ZRUN_ERR_SYNTAX  3u

/* Catchable JS exceptions */
ZRunValue zrun_throw_type_error(ZRunEngine *engine, const uint8_t *msg_ptr, size_t msg_len);
ZRunValue zrun_throw_range_error(ZRunEngine *engine, const uint8_t *msg_ptr, size_t msg_len);
ZRunValue zrun_throw_error(ZRunEngine *engine, const uint8_t *msg_ptr, size_t msg_len);
ZRunValue zrun_new_error_object(ZRunEngine *engine, const uint8_t *msg_ptr, size_t msg_len);
ZRunValue zrun_new_typed_error(ZRunEngine *engine, uint32_t kind, const uint8_t *msg_ptr, size_t msg_len);
ZRunValue zrun_throw_value(ZRunEngine *engine, ZRunValue val);

#ifdef __cplusplus
}
#endif

#endif /* ZRUN_H */
