//! Lightweight ~2 KB C-ABI stub for `z-regex` (`libzregex-stub.a` / `.so`).
//!
//! Exports the exact 8 `zregex_sdk_*` symbols expected by `libzrun-core`,
//! allowing `regex = false` (in `z-run` CLI or `zrun.toml` SDK projects) to
//! drop the ~1.6 MB regex engine at link time (~2 s) without recompiling
//! `libzrun-core`.
const std = @import("std");

pub const SdkRegex = opaque {};

pub export fn zregex_sdk_compile(
    _: [*]const u8,
    _: usize,
    _: u32,
    out_group_count: *u32,
    out_named_count: *usize,
    out_err_code: *u32,
) callconv(.c) ?*SdkRegex {
    out_group_count.* = 0;
    out_named_count.* = 0;
    // Map to error.InvalidPattern (catchable SyntaxError in JS).
    out_err_code.* = 2;
    return null;
}

pub export fn zregex_sdk_free(_: ?*SdkRegex) callconv(.c) void {}

pub export fn zregex_sdk_named_group(
    _: *const SdkRegex,
    _: usize,
    out_len: *usize,
    out_group_index: *u16,
) callconv(.c) ?[*]const u8 {
    out_len.* = 0;
    out_group_index.* = 0;
    return null;
}

pub export fn zregex_sdk_exec_wtf8(
    _: *const SdkRegex,
    _: [*]const u8,
    _: usize,
    _: usize,
    _: u8,
    _: [*]usize,
    _: usize,
    _: usize,
    _: usize,
    _: usize,
) callconv(.c) c_int {
    return 0;
}

pub export fn zregex_sdk_exec_utf16(
    _: *const SdkRegex,
    _: [*]const u16,
    _: usize,
    _: usize,
    _: u8,
    _: [*]usize,
    _: usize,
    _: usize,
    _: usize,
    _: usize,
) callconv(.c) c_int {
    return 0;
}

pub export fn zregex_sdk_advance_wtf8(
    _: *const SdkRegex,
    _: [*]const u8,
    subject_len: usize,
    index: usize,
) callconv(.c) usize {
    return if (index < subject_len) index + 1 else subject_len;
}

pub export fn zregex_sdk_advance_utf16(
    _: *const SdkRegex,
    _: [*]const u16,
    subject_len: usize,
    index: usize,
) callconv(.c) usize {
    return if (index < subject_len) index + 1 else subject_len;
}

pub export fn zregex_sdk_unicode_is_in_category(_: u32, _: u8) callconv(.c) bool {
    return false;
}
