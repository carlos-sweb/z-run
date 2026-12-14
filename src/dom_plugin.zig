//! z-run Plugin C-ABI adapter for `z-dom` (`libzdom` + `libzhtml` + `libzcss`).
//!
//! Zero-libc static compatible (`std.heap.smp_allocator`, `extern fn`).
//! Exports `zrun_plugin_dom_init(engine)` registering standard Web DOM classes:
//!   - `DOM.parse(html)` / `DOM.mount(html)`
//!   - `DOMParser`, `Document`, `DocumentFragment`, `Node`, `Element`, `HTMLElement`
//!   - `Event`, `CustomEvent`, `getComputedStyle(el)`
//!   - Full compatibility with UmbrellaJS, Zepto, and standard DOM manipulation.
const std = @import("std");

const gpa = std.heap.smp_allocator;

pub const ZRunEngine = opaque {};
pub const ZRunValue = u64;
pub const ZRunFinalizer = *const fn (ptr: ?*anyopaque) callconv(.c) void;
pub const ZRunNativeFn = *const fn (
    engine: *ZRunEngine,
    user_ctx: ?*anyopaque,
    this_val: ZRunValue,
    args: [*]const ZRunValue,
    argc: usize,
) callconv(.c) ZRunValue;

// --- z-run C-ABI imports ---
extern fn zrun_abi_version() callconv(.c) u32;
extern fn zrun_create_ex(features: u32) callconv(.c) ?*ZRunEngine;
extern fn zrun_destroy(engine: *ZRunEngine) callconv(.c) void;
extern fn zrun_eval(engine: *ZRunEngine, code_ptr: [*]const u8, code_len: usize, is_ts: bool) callconv(.c) c_int;
extern fn zrun_get_global(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize) callconv(.c) ZRunValue;
extern fn zrun_new_function(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize, arity: u16, fn_ptr: ZRunNativeFn, user_ctx: ?*anyopaque) callconv(.c) ZRunValue;
extern fn zrun_define_global(engine: *ZRunEngine, name_ptr: [*]const u8, name_len: usize, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_val_undefined() callconv(.c) ZRunValue;
extern fn zrun_val_null() callconv(.c) ZRunValue;
extern fn zrun_val_bool(b: bool) callconv(.c) ZRunValue;
extern fn zrun_val_number(n: f64) callconv(.c) ZRunValue;
extern fn zrun_val_is_number(v: ZRunValue) callconv(.c) bool;
extern fn zrun_val_as_number(v: ZRunValue) callconv(.c) f64;
extern fn zrun_to_string(engine: *ZRunEngine, v: ZRunValue) callconv(.c) ZRunValue;
extern fn zrun_to_bool(v: ZRunValue) callconv(.c) bool;
extern fn zrun_string_slice(v: ZRunValue, out_len: *usize) callconv(.c) ?[*]const u8;
extern fn zrun_new_string(engine: *ZRunEngine, ptr: [*]const u8, len: usize) callconv(.c) ZRunValue;
extern fn zrun_new_object(engine: *ZRunEngine) callconv(.c) ZRunValue;
extern fn zrun_set_prop(engine: *ZRunEngine, obj: ZRunValue, key_ptr: [*]const u8, key_len: usize, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_new_array(engine: *ZRunEngine) callconv(.c) ZRunValue;
extern fn zrun_array_push(engine: *ZRunEngine, arr: ZRunValue, val: ZRunValue) callconv(.c) c_int;
extern fn zrun_new_external(engine: *ZRunEngine, ptr: ?*anyopaque, type_tag: u32, finalizer: ?ZRunFinalizer) callconv(.c) ZRunValue;
extern fn zrun_get_external(engine: *ZRunEngine, val: ZRunValue, type_tag: u32) callconv(.c) ?*anyopaque;
extern fn zrun_throw_error(engine: *ZRunEngine, msg_ptr: [*]const u8, msg_len: usize) callconv(.c) ZRunValue;

// --- z-dom & z-html C-ABI imports ---
const ZDomDoc = opaque {};
const ZDomNode = opaque {};
const ZDomComputed = opaque {};

const CStr = extern struct {
    ptr: [*]const u8,
    len: usize,
    fn slice(self: CStr) []const u8 {
        return if (self.len == 0) "" else self.ptr[0..self.len];
    }
};

extern fn zdom_abi_version() callconv(.c) u32;
extern fn zdom_document_parse(html: ?[*]const u8, len: usize) callconv(.c) ?*ZDomDoc;
extern fn zdom_document_destroy(doc: ?*ZDomDoc) callconv(.c) void;
extern fn zdom_document_root(doc: ?*const ZDomDoc) callconv(.c) ?*ZDomNode;
extern fn zdom_document_html(doc: ?*const ZDomDoc) callconv(.c) ?*ZDomNode;
extern fn zdom_document_head(doc: ?*const ZDomDoc) callconv(.c) ?*ZDomNode;
extern fn zdom_document_body(doc: ?*const ZDomDoc) callconv(.c) ?*ZDomNode;
extern fn zdom_document_get_element_by_id(doc: ?*const ZDomDoc, id: ?[*]const u8, id_len: usize) callconv(.c) ?*ZDomNode;

extern fn zdom_query_selector(root: ?*ZDomNode, sel: ?[*]const u8, sel_len: usize) callconv(.c) ?*ZDomNode;
extern fn zdom_query_selector_all(root: ?*ZDomNode, sel: ?[*]const u8, sel_len: usize, out_nodes: *?[*]*ZDomNode, out_len: *usize) callconv(.c) c_int;
extern fn zdom_node_list_destroy(nodes: ?[*]*ZDomNode, len: usize) callconv(.c) void;
extern fn zdom_node_matches(node: ?*const ZDomNode, sel: ?[*]const u8, sel_len: usize) callconv(.c) c_int;
extern fn zdom_node_closest(node: ?*ZDomNode, sel: ?[*]const u8, sel_len: usize) callconv(.c) ?*ZDomNode;

extern fn zdom_create_element(doc: ?*ZDomDoc, tag: ?[*]const u8, tag_len: usize) callconv(.c) ?*ZDomNode;
extern fn zdom_create_text(doc: ?*ZDomDoc, text: ?[*]const u8, text_len: usize) callconv(.c) ?*ZDomNode;
extern fn zdom_create_comment(doc: ?*ZDomDoc, text: ?[*]const u8, text_len: usize) callconv(.c) ?*ZDomNode;
extern fn zdom_create_document_fragment(doc: ?*ZDomDoc) callconv(.c) ?*ZDomNode;
extern fn zdom_clone_node(doc: ?*ZDomDoc, node: ?*const ZDomNode, deep: c_int) callconv(.c) ?*ZDomNode;
extern fn zdom_append_child(doc: ?*ZDomDoc, parent: ?*ZDomNode, child: ?*ZDomNode) callconv(.c) c_int;
extern fn zdom_insert_before(doc: ?*ZDomDoc, parent: ?*ZDomNode, child: ?*ZDomNode, ref: ?*ZDomNode) callconv(.c) c_int;
extern fn zdom_remove_child(doc: ?*ZDomDoc, parent: ?*ZDomNode, child: ?*ZDomNode) callconv(.c) c_int;
extern fn zdom_replace_child(doc: ?*ZDomDoc, parent: ?*ZDomNode, new_child: ?*ZDomNode, old_child: ?*ZDomNode) callconv(.c) c_int;
extern fn zdom_insert_adjacent_html(doc: ?*ZDomDoc, node: ?*ZDomNode, pos: c_int, html: ?[*]const u8, html_len: usize) callconv(.c) c_int;
extern fn zdom_node_normalize(doc: ?*ZDomDoc, node: ?*ZDomNode) callconv(.c) c_int;
extern fn zdom_node_is_connected(doc: ?*const ZDomDoc, node: ?*const ZDomNode) callconv(.c) c_int;
extern fn zdom_node_compare_document_position(doc: ?*const ZDomDoc, a: ?*const ZDomNode, b: ?*const ZDomNode) callconv(.c) u16;
extern fn zdom_set_attribute(doc: ?*ZDomDoc, node: ?*ZDomNode, name: ?[*]const u8, name_len: usize, val: ?[*]const u8, val_len: usize) callconv(.c) c_int;
extern fn zdom_remove_attribute(node: ?*ZDomNode, name: ?[*]const u8, name_len: usize) callconv(.c) c_int;
extern fn zdom_get_attribute(node: ?*const ZDomNode, name: ?[*]const u8, name_len: usize) callconv(.c) CStr;
extern fn zdom_set_text_content(doc: ?*ZDomDoc, node: ?*ZDomNode, text: ?[*]const u8, text_len: usize) callconv(.c) c_int;
extern fn zdom_set_inner_html(doc: ?*ZDomDoc, node: ?*ZDomNode, html: ?[*]const u8, html_len: usize) callconv(.c) c_int;
extern fn zdom_node_set_state(doc: ?*ZDomDoc, node: ?*const ZDomNode, mask: u16, enabled: c_int) callconv(.c) c_int;
extern fn zdom_node_has_state(doc: ?*const ZDomDoc, node: ?*const ZDomNode, mask: u16) callconv(.c) c_int;
extern fn zdom_document_set_focus(doc: ?*ZDomDoc, node: ?*ZDomNode) callconv(.c) c_int;
extern fn zdom_document_active_element(doc: ?*const ZDomDoc) callconv(.c) ?*ZDomNode;
extern fn zdom_style_set_property(doc: ?*ZDomDoc, node: ?*ZDomNode, prop: ?[*]const u8, prop_len: usize, val: ?[*]const u8, val_len: usize, important: c_int) callconv(.c) c_int;
extern fn zdom_style_remove_property(doc: ?*ZDomDoc, node: ?*ZDomNode, prop: ?[*]const u8, prop_len: usize) callconv(.c) c_int;
extern fn zdom_style_get_property(node: ?*const ZDomNode, prop: ?[*]const u8, prop_len: usize, out_ptr: *?[*]u8, out_len: *usize) callconv(.c) c_int;
extern fn zdom_form_set_value(doc: ?*ZDomDoc, node: ?*const ZDomNode, val: ?[*]const u8, val_len: usize) callconv(.c) c_int;
extern fn zdom_form_get_value(doc: ?*const ZDomDoc, node: ?*const ZDomNode) callconv(.c) CStr;
extern fn zdom_form_reset(doc: ?*ZDomDoc, form_node: ?*const ZDomNode) callconv(.c) void;
extern fn zdom_attach_shadow(doc: ?*ZDomDoc, host: ?*ZDomNode, mode: u8) callconv(.c) ?*ZDomNode;
extern fn zdom_get_shadow_root(doc: ?*const ZDomDoc, host: ?*const ZDomNode) callconv(.c) ?*ZDomNode;
extern fn zdom_shadow_slot_assigned_nodes(doc: ?*const ZDomDoc, shadow_root: ?*const ZDomNode, slot_node: ?*const ZDomNode, out_nodes: *?[*]*ZDomNode, out_len: *usize) callconv(.c) c_int;

extern fn zdom_classlist_contains(node: ?*const ZDomNode, cls: ?[*]const u8, cls_len: usize) callconv(.c) c_int;
extern fn zdom_classlist_add(doc: ?*ZDomDoc, node: ?*ZDomNode, cls: ?[*]const u8, cls_len: usize) callconv(.c) c_int;
extern fn zdom_classlist_remove(doc: ?*ZDomDoc, node: ?*ZDomNode, cls: ?[*]const u8, cls_len: usize) callconv(.c) c_int;
extern fn zdom_classlist_toggle(doc: ?*ZDomDoc, node: ?*ZDomNode, cls: ?[*]const u8, cls_len: usize) callconv(.c) c_int;

extern fn zdom_serialize_document(doc: ?*const ZDomDoc, out_ptr: *?[*]u8, out_len: *usize) callconv(.c) c_int;
extern fn zdom_node_outer_html(node: ?*const ZDomNode, out_ptr: *?[*]u8, out_len: *usize) callconv(.c) c_int;
extern fn zdom_node_inner_html(node: ?*const ZDomNode, out_ptr: *?[*]u8, out_len: *usize) callconv(.c) c_int;
extern fn zdom_node_text_content(node: ?*const ZDomNode, out_ptr: *?[*]u8, out_len: *usize) callconv(.c) c_int;
extern fn zdom_string_destroy(ptr: ?[*]u8, len: usize) callconv(.c) void;

extern fn zdom_document_add_stylesheet(doc: ?*ZDomDoc, css: ?[*]const u8, css_len: usize) callconv(.c) c_int;
extern fn zdom_get_computed_style(doc: ?*ZDomDoc, node: ?*const ZDomNode, env: ?*const anyopaque) callconv(.c) ?*ZDomComputed;
extern fn zdom_computed_destroy(style: ?*ZDomComputed) callconv(.c) void;
extern fn zdom_computed_get_color(style: ?*const ZDomComputed, prop: ?[*]const u8, prop_len: usize, r: *f32, g: *f32, b: *f32, a: *f32) callconv(.c) c_int;
extern fn zdom_computed_get_length_px(style: ?*const ZDomComputed, prop: ?[*]const u8, prop_len: usize, px: *f64) callconv(.c) c_int;
extern fn zdom_computed_get_raw(style: ?*const ZDomComputed, prop: ?[*]const u8, prop_len: usize, out_ptr: *?[*]u8, out_len: *usize) callconv(.c) c_int;

// Direct node traversal from libzhtml (already linked via libzdom)
extern fn zhtml_node_get_kind(node: ?*const ZDomNode) callconv(.c) c_int;
extern fn zhtml_node_tag_name(node: ?*const ZDomNode) callconv(.c) CStr;
extern fn zhtml_node_data(node: ?*const ZDomNode) callconv(.c) CStr;
extern fn zhtml_node_parent(node: ?*const ZDomNode) callconv(.c) ?*ZDomNode;
extern fn zhtml_node_first_child(node: ?*const ZDomNode) callconv(.c) ?*ZDomNode;
extern fn zhtml_node_last_child(node: ?*const ZDomNode) callconv(.c) ?*ZDomNode;
extern fn zhtml_node_prev_sibling(node: ?*const ZDomNode) callconv(.c) ?*ZDomNode;
extern fn zhtml_node_next_sibling(node: ?*const ZDomNode) callconv(.c) ?*ZDomNode;

const TAG_DOC: u32 = 0x5A444F4D; // "ZDOM"
const TAG_SANDBOX: u32 = 0x5A534258; // "ZSBX"

/// Isolated JS + DOM Sandbox backed by its own zero-capability `ZRunEngine`
/// (`zrun_create_ex(0)` — no `os`, `fetch`, `Crypto`, `YAML`, `TOML`, etc.).
const SandboxBox = struct {
    engine: ?*ZRunEngine,

    fn init() !*SandboxBox {
        const eng = zrun_create_ex(0) orelse return error.OutOfMemory;
        errdefer zrun_destroy(eng);
        if (zrun_plugin_dom_init(eng) != 0) return error.InitFailed;
        const b = try gpa.create(SandboxBox);
        b.* = .{ .engine = eng };
        return b;
    }

    fn close(self: *SandboxBox) void {
        if (self.engine) |eng| {
            self.engine = null;
            zrun_destroy(eng);
        }
    }

    fn deinit(self: *SandboxBox) void {
        self.close();
        gpa.destroy(self);
    }
};

fn sandboxFinalizer(ptr: ?*anyopaque) callconv(.c) void {
    if (ptr) |p| {
        const box: *SandboxBox = @ptrCast(@alignCast(p));
        box.deinit();
    }
}

fn getSandboxBox(engine: *ZRunEngine, v: ZRunValue) ?*SandboxBox {
    const p = zrun_get_external(engine, v, TAG_SANDBOX) orelse return null;
    return @ptrCast(@alignCast(p));
}

fn fnSbCreate(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const html = if (argc >= 1) getStr(engine, args[0]) else "";
    const box = SandboxBox.init() catch
        return zrun_throw_error(engine, "z-dom: failed to create isolated sandbox", 40);
    errdefer box.deinit();

    const sb_eng = box.engine.?;
    const html_val = newStr(sb_eng, html);
    _ = zrun_define_global(sb_eng, "__zsb_init_html", 15, html_val);
    const mount_js = "DOM.mount(globalThis.__zsb_init_html); delete globalThis.__zsb_init_html; delete DOM.createSandbox;";
    if (zrun_eval(sb_eng, mount_js.ptr, mount_js.len, false) != 0) {
        box.deinit();
        return zrun_throw_error(engine, "z-dom: failed to mount HTML in sandbox", 38);
    }
    return zrun_new_external(engine, box, TAG_SANDBOX, sandboxFinalizer);
}

fn fnSbExec(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_undefined();
    const box = getSandboxBox(engine, args[0]) orelse
        return zrun_throw_error(engine, "z-dom: invalid sandbox handle", 29);
    const sb_eng = box.engine orelse
        return zrun_throw_error(engine, "z-dom: sandbox has been destroyed", 33);
    const code = getStr(engine, args[1]);
    if (code.len == 0) return zrun_val_undefined();
    if (zrun_eval(sb_eng, code.ptr, code.len, false) != 0) {
        return zrun_throw_error(engine, "z-dom: sandbox execution failed", 31);
    }
    return zrun_val_undefined();
}

fn fnSbEvalJson(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_undefined();
    const box = getSandboxBox(engine, args[0]) orelse
        return zrun_throw_error(engine, "z-dom: invalid sandbox handle", 29);
    const sb_eng = box.engine orelse
        return zrun_throw_error(engine, "z-dom: sandbox has been destroyed", 33);
    const expr = getStr(engine, args[1]);
    if (expr.len == 0) return newStr(engine, "undefined");

    const prefix = "globalThis.__zsb_err=\"\";globalThis.__zsb_out=\"undefined\";try{const __v=(";
    const suffix = ");globalThis.__zsb_out=(__v===undefined)?\"undefined\":JSON.stringify(__v);}catch(__e){globalThis.__zsb_err=(__e&&__e.message)?String(__e.message):String(__e);}";
    const wrapped = gpa.alloc(u8, prefix.len + expr.len + suffix.len) catch
        return zrun_throw_error(engine, "z-dom: out of memory", 20);
    defer gpa.free(wrapped);
    @memcpy(wrapped[0..prefix.len], prefix);
    @memcpy(wrapped[prefix.len..][0..expr.len], expr);
    @memcpy(wrapped[prefix.len + expr.len ..], suffix);

    if (zrun_eval(sb_eng, wrapped.ptr, wrapped.len, false) != 0) {
        return zrun_throw_error(engine, "z-dom: sandbox eval syntax/runtime error", 40);
    }

    const err_val = zrun_get_global(sb_eng, "__zsb_err", 9);
    var err_len: usize = 0;
    if (zrun_string_slice(err_val, &err_len)) |err_ptr| {
        if (err_len > 0) {
            return zrun_throw_error(engine, err_ptr, err_len);
        }
    }

    const out_val = zrun_get_global(sb_eng, "__zsb_out", 9);
    var out_len: usize = 0;
    if (zrun_string_slice(out_val, &out_len)) |out_ptr| {
        return zrun_new_string(engine, out_ptr, out_len);
    }
    return newStr(engine, "undefined");
}

fn fnSbSetGlobalJson(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_undefined();
    const box = getSandboxBox(engine, args[0]) orelse
        return zrun_throw_error(engine, "z-dom: invalid sandbox handle", 29);
    const sb_eng = box.engine orelse
        return zrun_throw_error(engine, "z-dom: sandbox has been destroyed", 33);
    const key = getStr(engine, args[1]);
    const json = getStr(engine, args[2]);
    _ = zrun_define_global(sb_eng, "__zsb_k", 7, newStr(sb_eng, key));
    _ = zrun_define_global(sb_eng, "__zsb_v", 7, newStr(sb_eng, json));
    const set_js = "globalThis[globalThis.__zsb_k] = JSON.parse(globalThis.__zsb_v); delete globalThis.__zsb_k; delete globalThis.__zsb_v;";
    if (zrun_eval(sb_eng, set_js.ptr, set_js.len, false) != 0) {
        return zrun_throw_error(engine, "z-dom: failed to set sandbox global", 35);
    }
    return zrun_val_undefined();
}

fn fnSbDestroy(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 1) return zrun_val_undefined();
    const box = getSandboxBox(engine, args[0]) orelse return zrun_val_undefined();
    box.close();
    return zrun_val_undefined();
}

/// Per-Document wrapper holding the native `zdom_document*` and a portable
/// `u32` handle table for `ZDomNode*` (index 1..N; 0 = null).
const DocBox = struct {
    doc: *ZDomDoc,
    nodes: std.ArrayList(*ZDomNode) = .empty,
    ptr_to_id: std.AutoHashMap(usize, u32),

    fn init(doc: *ZDomDoc) !*DocBox {
        const b = try gpa.create(DocBox);
        b.* = .{
            .doc = doc,
            .ptr_to_id = std.AutoHashMap(usize, u32).init(gpa),
        };
        return b;
    }

    fn deinit(self: *DocBox) void {
        self.ptr_to_id.deinit();
        self.nodes.deinit(gpa);
        zdom_document_destroy(self.doc);
        gpa.destroy(self);
    }

    fn intern(self: *DocBox, node_opt: ?*ZDomNode) u32 {
        const n = node_opt orelse return 0;
        const key = @intFromPtr(n);
        if (self.ptr_to_id.get(key)) |id| return id;
        const new_id: u32 = @intCast(self.nodes.items.len + 1);
        self.nodes.append(gpa, n) catch return 0;
        self.ptr_to_id.put(key, new_id) catch return 0;
        return new_id;
    }

    fn resolve(self: *const DocBox, id_val: ZRunValue) ?*ZDomNode {
        if (!zrun_val_is_number(id_val)) return null;
        const f = zrun_val_as_number(id_val);
        if (f < 1) return null;
        const idx: usize = @intFromFloat(f);
        if (idx == 0 or idx > self.nodes.items.len) return null;
        return self.nodes.items[idx - 1];
    }
};

fn docFinalizer(ptr: ?*anyopaque) callconv(.c) void {
    if (ptr) |p| {
        const box: *DocBox = @ptrCast(@alignCast(p));
        box.deinit();
    }
}

fn getDocBox(engine: *ZRunEngine, v: ZRunValue) ?*DocBox {
    const p = zrun_get_external(engine, v, TAG_DOC) orelse return null;
    return @ptrCast(@alignCast(p));
}

fn getStr(engine: *ZRunEngine, v: ZRunValue) []const u8 {
    const s_val = zrun_to_string(engine, v);
    var len: usize = 0;
    const ptr = zrun_string_slice(s_val, &len) orelse return "";
    return ptr[0..len];
}

fn newStr(engine: *ZRunEngine, s: []const u8) ZRunValue {
    return zrun_new_string(engine, if (s.len == 0) "" else s.ptr, s.len);
}

fn retNodeId(box: *DocBox, n: ?*ZDomNode) ZRunValue {
    const id = box.intern(n);
    return if (id == 0) zrun_val_null() else zrun_val_number(@floatFromInt(id));
}

// --- Native bridge functions ---
fn fnParse(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const html = if (argc >= 1) getStr(engine, args[0]) else "";
    const raw = zdom_document_parse(if (html.len == 0) null else html.ptr, html.len) orelse
        return zrun_throw_error(engine, "z-dom: parse failed", 19);
    const box = DocBox.init(raw) catch {
        zdom_document_destroy(raw);
        return zrun_throw_error(engine, "z-dom: out of memory", 20);
    };
    return zrun_new_external(engine, box, TAG_DOC, docFinalizer);
}

fn fnDocRoot(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 1) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    return retNodeId(box, zdom_document_root(box.doc));
}

fn fnDocHtml(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 1) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    return retNodeId(box, zdom_document_html(box.doc));
}

fn fnDocHead(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 1) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    return retNodeId(box, zdom_document_head(box.doc));
}

fn fnDocBody(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 1) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    return retNodeId(box, zdom_document_body(box.doc));
}

fn fnGetById(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const id = getStr(engine, args[1]);
    return retNodeId(box, zdom_document_get_element_by_id(box.doc, if (id.len == 0) null else id.ptr, id.len));
}

fn fnQuerySelector(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const root = box.resolve(args[1]) orelse return zrun_val_null();
    const sel = getStr(engine, args[2]);
    return retNodeId(box, zdom_query_selector(root, if (sel.len == 0) null else sel.ptr, sel.len));
}

fn fnQuerySelectorAll(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const arr = zrun_new_array(engine);
    if (argc < 3) return arr;
    const box = getDocBox(engine, args[0]) orelse return arr;
    const root = box.resolve(args[1]) orelse return arr;
    const sel = getStr(engine, args[2]);
    var nodes: ?[*]*ZDomNode = null;
    var count: usize = 0;
    if (zdom_query_selector_all(root, if (sel.len == 0) null else sel.ptr, sel.len, &nodes, &count) != 0) return arr;
    defer zdom_node_list_destroy(nodes, count);
    if (nodes) |list| {
        for (0..count) |i| {
            _ = zrun_array_push(engine, arr, retNodeId(box, list[i]));
        }
    }
    return arr;
}

fn fnMatches(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_bool(false);
    const box = getDocBox(engine, args[0]) orelse return zrun_val_bool(false);
    const node = box.resolve(args[1]) orelse return zrun_val_bool(false);
    const sel = getStr(engine, args[2]);
    return zrun_val_bool(zdom_node_matches(node, if (sel.len == 0) null else sel.ptr, sel.len) != 0);
}

fn fnClosest(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const node = box.resolve(args[1]) orelse return zrun_val_null();
    const sel = getStr(engine, args[2]);
    return retNodeId(box, zdom_node_closest(node, if (sel.len == 0) null else sel.ptr, sel.len));
}

fn fnNodeKind(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_number(0);
    const box = getDocBox(engine, args[0]) orelse return zrun_val_number(0);
    const node = box.resolve(args[1]) orelse return zrun_val_number(0);
    // Map zhtml_node_kind -> standard DOM nodeType
    const k = zhtml_node_get_kind(node);
    const dom_type: f64 = switch (k) {
        0 => 9, // DOCUMENT_NODE
        1 => 10, // DOCUMENT_TYPE_NODE
        2 => 1, // ELEMENT_NODE
        3 => 3, // TEXT_NODE
        4 => 8, // COMMENT_NODE
        else => 0,
    };
    return zrun_val_number(dom_type);
}

fn fnTagName(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return newStr(engine, "");
    const box = getDocBox(engine, args[0]) orelse return newStr(engine, "");
    const node = box.resolve(args[1]) orelse return newStr(engine, "");
    return newStr(engine, zhtml_node_tag_name(node).slice());
}

fn fnNodeData(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return newStr(engine, "");
    const box = getDocBox(engine, args[0]) orelse return newStr(engine, "");
    const node = box.resolve(args[1]) orelse return newStr(engine, "");
    return newStr(engine, zhtml_node_data(node).slice());
}

fn fnParent(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const node = box.resolve(args[1]) orelse return zrun_val_null();
    return retNodeId(box, zhtml_node_parent(node));
}

fn fnFirstChild(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const node = box.resolve(args[1]) orelse return zrun_val_null();
    return retNodeId(box, zhtml_node_first_child(node));
}

fn fnLastChild(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const node = box.resolve(args[1]) orelse return zrun_val_null();
    return retNodeId(box, zhtml_node_last_child(node));
}

fn fnPrevSibling(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const node = box.resolve(args[1]) orelse return zrun_val_null();
    return retNodeId(box, zhtml_node_prev_sibling(node));
}

fn fnNextSibling(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const node = box.resolve(args[1]) orelse return zrun_val_null();
    return retNodeId(box, zhtml_node_next_sibling(node));
}

fn fnGetAttr(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const node = box.resolve(args[1]) orelse return zrun_val_null();
    const name = getStr(engine, args[2]);
    const val = zdom_get_attribute(node, if (name.len == 0) null else name.ptr, name.len);
    if (val.len == 0) return zrun_val_null();
    return newStr(engine, val.slice());
}

fn fnSetAttr(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 4) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const node = box.resolve(args[1]) orelse return zrun_val_undefined();
    const name = getStr(engine, args[2]);
    const val = getStr(engine, args[3]);
    _ = zdom_set_attribute(box.doc, node, name.ptr, name.len, if (val.len == 0) null else val.ptr, val.len);
    return zrun_val_undefined();
}

fn fnRemoveAttr(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const node = box.resolve(args[1]) orelse return zrun_val_undefined();
    const name = getStr(engine, args[2]);
    _ = zdom_remove_attribute(node, name.ptr, name.len);
    return zrun_val_undefined();
}

fn fnClassContains(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_bool(false);
    const box = getDocBox(engine, args[0]) orelse return zrun_val_bool(false);
    const node = box.resolve(args[1]) orelse return zrun_val_bool(false);
    const cls = getStr(engine, args[2]);
    return zrun_val_bool(zdom_classlist_contains(node, if (cls.len == 0) null else cls.ptr, cls.len) != 0);
}

fn fnClassAdd(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const node = box.resolve(args[1]) orelse return zrun_val_undefined();
    const cls = getStr(engine, args[2]);
    _ = zdom_classlist_add(box.doc, node, if (cls.len == 0) null else cls.ptr, cls.len);
    return zrun_val_undefined();
}

fn fnClassRemove(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const node = box.resolve(args[1]) orelse return zrun_val_undefined();
    const cls = getStr(engine, args[2]);
    _ = zdom_classlist_remove(box.doc, node, if (cls.len == 0) null else cls.ptr, cls.len);
    return zrun_val_undefined();
}

fn fnClassToggle(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_bool(false);
    const box = getDocBox(engine, args[0]) orelse return zrun_val_bool(false);
    const node = box.resolve(args[1]) orelse return zrun_val_bool(false);
    const cls = getStr(engine, args[2]);
    return zrun_val_bool(zdom_classlist_toggle(box.doc, node, if (cls.len == 0) null else cls.ptr, cls.len) == 1);
}

fn fnCreateElement(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const tag = getStr(engine, args[1]);
    return retNodeId(box, zdom_create_element(box.doc, tag.ptr, tag.len));
}

fn fnCreateText(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const txt = getStr(engine, args[1]);
    return retNodeId(box, zdom_create_text(box.doc, if (txt.len == 0) null else txt.ptr, txt.len));
}

fn fnCloneNode(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const node = box.resolve(args[1]) orelse return zrun_val_null();
    const deep: c_int = if (zrun_to_bool(args[2])) 1 else 0;
    return retNodeId(box, zdom_clone_node(box.doc, node, deep));
}

fn fnAppendChild(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const p = box.resolve(args[1]) orelse return zrun_val_undefined();
    const c = box.resolve(args[2]) orelse return zrun_val_undefined();
    _ = zdom_append_child(box.doc, p, c);
    return zrun_val_undefined();
}

fn fnInsertBefore(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 4) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const p = box.resolve(args[1]) orelse return zrun_val_undefined();
    const c = box.resolve(args[2]) orelse return zrun_val_undefined();
    const ref = box.resolve(args[3]);
    _ = zdom_insert_before(box.doc, p, c, ref);
    return zrun_val_undefined();
}

fn fnRemoveChild(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const p = box.resolve(args[1]) orelse return zrun_val_undefined();
    const c = box.resolve(args[2]) orelse return zrun_val_undefined();
    _ = zdom_remove_child(box.doc, p, c);
    return zrun_val_undefined();
}

fn fnGetOuterHtml(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return newStr(engine, "");
    const box = getDocBox(engine, args[0]) orelse return newStr(engine, "");
    const n = box.resolve(args[1]) orelse return newStr(engine, "");
    var ptr: ?[*]u8 = null;
    var len: usize = 0;
    if (zdom_node_outer_html(n, &ptr, &len) != 0) return newStr(engine, "");
    defer zdom_string_destroy(ptr, len);
    return newStr(engine, if (ptr != null and len > 0) ptr.?[0..len] else "");
}

fn fnGetInnerHtml(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return newStr(engine, "");
    const box = getDocBox(engine, args[0]) orelse return newStr(engine, "");
    const n = box.resolve(args[1]) orelse return newStr(engine, "");
    var ptr: ?[*]u8 = null;
    var len: usize = 0;
    if (zdom_node_inner_html(n, &ptr, &len) != 0) return newStr(engine, "");
    defer zdom_string_destroy(ptr, len);
    return newStr(engine, if (ptr != null and len > 0) ptr.?[0..len] else "");
}

fn fnSetInnerHtml(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const n = box.resolve(args[1]) orelse return zrun_val_undefined();
    const html = getStr(engine, args[2]);
    _ = zdom_set_inner_html(box.doc, n, if (html.len == 0) null else html.ptr, html.len);
    return zrun_val_undefined();
}

fn fnGetTextContent(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return newStr(engine, "");
    const box = getDocBox(engine, args[0]) orelse return newStr(engine, "");
    const n = box.resolve(args[1]) orelse return newStr(engine, "");
    var ptr: ?[*]u8 = null;
    var len: usize = 0;
    if (zdom_node_text_content(n, &ptr, &len) != 0) return newStr(engine, "");
    defer zdom_string_destroy(ptr, len);
    return newStr(engine, if (ptr != null and len > 0) ptr.?[0..len] else "");
}

fn fnSetTextContent(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const n = box.resolve(args[1]) orelse return zrun_val_undefined();
    const txt = getStr(engine, args[2]);
    _ = zdom_set_text_content(box.doc, n, if (txt.len == 0) null else txt.ptr, txt.len);
    return zrun_val_undefined();
}

fn fnSerializeDoc(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 1) return newStr(engine, "");
    const box = getDocBox(engine, args[0]) orelse return newStr(engine, "");
    var ptr: ?[*]u8 = null;
    var len: usize = 0;
    if (zdom_serialize_document(box.doc, &ptr, &len) != 0) return newStr(engine, "");
    defer zdom_string_destroy(ptr, len);
    return newStr(engine, if (ptr != null and len > 0) ptr.?[0..len] else "");
}

fn fnAddStylesheet(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const css = getStr(engine, args[1]);
    _ = zdom_document_add_stylesheet(box.doc, if (css.len == 0) null else css.ptr, css.len);
    return zrun_val_undefined();
}

fn fnGetComputedProp(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return newStr(engine, "");
    const box = getDocBox(engine, args[0]) orelse return newStr(engine, "");
    const n = box.resolve(args[1]) orelse return newStr(engine, "");
    const prop = getStr(engine, args[2]);
    const cs = zdom_get_computed_style(box.doc, n, null) orelse return newStr(engine, "");
    defer zdom_computed_destroy(cs);

    // Format sRGB colors as standard "rgb(r, g, b)" / "rgba(r, g, b, a)"
    var r: f32 = 0;
    var g: f32 = 0;
    var b: f32 = 0;
    var a: f32 = 0;
    if (zdom_computed_get_color(cs, prop.ptr, prop.len, &r, &g, &b, &a) == 0) {
        var buf: [64]u8 = undefined;
        const ri: u32 = @intFromFloat(@round(r * 255.0));
        const gi: u32 = @intFromFloat(@round(g * 255.0));
        const bi: u32 = @intFromFloat(@round(b * 255.0));
        const s = if (a >= 0.999)
            std.fmt.bufPrint(&buf, "rgb({d}, {d}, {d})", .{ ri, gi, bi }) catch ""
        else
            std.fmt.bufPrint(&buf, "rgba({d}, {d}, {d}, {d:.2})", .{ ri, gi, bi, a }) catch "";
        return newStr(engine, s);
    }

    var px: f64 = 0;
    if (zdom_computed_get_length_px(cs, prop.ptr, prop.len, &px) == 0) {
        var buf: [64]u8 = undefined;
        const s = if (@floor(px) == px)
            std.fmt.bufPrint(&buf, "{d:.0}px", .{px}) catch ""
        else
            std.fmt.bufPrint(&buf, "{d:.2}px", .{px}) catch "";
        return newStr(engine, s);
    }

    var raw_ptr: ?[*]u8 = null;
    var raw_len: usize = 0;
    if (zdom_computed_get_raw(cs, prop.ptr, prop.len, &raw_ptr, &raw_len) == 0) {
        defer zdom_string_destroy(raw_ptr, raw_len);
        return newStr(engine, if (raw_ptr != null and raw_len > 0) raw_ptr.?[0..raw_len] else "");
    }
    return newStr(engine, "");
}

// --- z-dom v1.0.0 Native Bridge Extensions ---
fn fnCreateComment(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const s = getStr(engine, args[1]);
    return retNodeId(box, zdom_create_comment(box.doc, if (s.len == 0) null else s.ptr, s.len));
}

fn fnCreateFragment(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 1) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    return retNodeId(box, zdom_create_document_fragment(box.doc));
}

fn fnReplaceChild(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 4) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const parent = box.resolve(args[1]) orelse return zrun_val_undefined();
    const nc = box.resolve(args[2]) orelse return zrun_val_undefined();
    const oc = box.resolve(args[3]) orelse return zrun_val_undefined();
    const rc = zdom_replace_child(box.doc, parent, nc, oc);
    if (rc == 5) return zrun_throw_error(engine, "HierarchyRequestError", 21);
    if (rc == 4) return zrun_throw_error(engine, "NotFoundError", 13);
    return zrun_val_undefined();
}

fn fnInsertAdjacentHtml(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 4) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const node = box.resolve(args[1]) orelse return zrun_val_undefined();
    const pos_s = getStr(engine, args[2]);
    const html = getStr(engine, args[3]);
    const pos: c_int = if (std.ascii.eqlIgnoreCase(pos_s, "beforebegin")) 0 else if (std.ascii.eqlIgnoreCase(pos_s, "afterbegin")) 1 else if (std.ascii.eqlIgnoreCase(pos_s, "beforeend")) 2 else if (std.ascii.eqlIgnoreCase(pos_s, "afterend")) 3 else return zrun_throw_error(engine, "SyntaxError: invalid insertAdjacentHTML position", 48);
    _ = zdom_insert_adjacent_html(box.doc, node, pos, if (html.len == 0) null else html.ptr, html.len);
    return zrun_val_undefined();
}

fn fnNormalize(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const node = box.resolve(args[1]) orelse return zrun_val_undefined();
    _ = zdom_node_normalize(box.doc, node);
    return zrun_val_undefined();
}

fn fnIsConnected(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_bool(false);
    const box = getDocBox(engine, args[0]) orelse return zrun_val_bool(false);
    const node = box.resolve(args[1]) orelse return zrun_val_bool(false);
    return zrun_val_bool(zdom_node_is_connected(box.doc, node) != 0);
}

fn fnCompareDocPos(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_number(1);
    const box = getDocBox(engine, args[0]) orelse return zrun_val_number(1);
    const a = box.resolve(args[1]) orelse return zrun_val_number(1);
    const b = box.resolve(args[2]) orelse return zrun_val_number(1);
    return zrun_val_number(@floatFromInt(zdom_node_compare_document_position(box.doc, a, b)));
}

fn fnSetState(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 4) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const node = box.resolve(args[1]) orelse return zrun_val_undefined();
    const mask: u16 = if (zrun_val_is_number(args[2])) @intFromFloat(zrun_val_as_number(args[2])) else 0;
    const on: c_int = if (zrun_to_bool(args[3])) 1 else 0;
    _ = zdom_node_set_state(box.doc, node, mask, on);
    return zrun_val_undefined();
}

fn fnHasState(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_bool(false);
    const box = getDocBox(engine, args[0]) orelse return zrun_val_bool(false);
    const node = box.resolve(args[1]) orelse return zrun_val_bool(false);
    const mask: u16 = if (zrun_val_is_number(args[2])) @intFromFloat(zrun_val_as_number(args[2])) else 0;
    return zrun_val_bool(zdom_node_has_state(box.doc, node, mask) != 0);
}

fn fnSetFocus(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const node = box.resolve(args[1]);
    _ = zdom_document_set_focus(box.doc, node);
    return zrun_val_undefined();
}

fn fnActiveElement(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 1) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    return retNodeId(box, zdom_document_active_element(box.doc));
}

fn fnStyleSetProp(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 4) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const node = box.resolve(args[1]) orelse return zrun_val_undefined();
    const prop = getStr(engine, args[2]);
    const val = getStr(engine, args[3]);
    const imp: c_int = if (argc >= 5 and zrun_to_bool(args[4])) 1 else 0;
    _ = zdom_style_set_property(box.doc, node, prop.ptr, prop.len, if (val.len == 0) null else val.ptr, val.len, imp);
    return zrun_val_undefined();
}

fn fnStyleRemoveProp(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_bool(false);
    const box = getDocBox(engine, args[0]) orelse return zrun_val_bool(false);
    const node = box.resolve(args[1]) orelse return zrun_val_bool(false);
    const prop = getStr(engine, args[2]);
    return zrun_val_bool(zdom_style_remove_property(box.doc, node, prop.ptr, prop.len) != 0);
}

fn fnStyleGetProp(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return newStr(engine, "");
    const box = getDocBox(engine, args[0]) orelse return newStr(engine, "");
    const node = box.resolve(args[1]) orelse return newStr(engine, "");
    const prop = getStr(engine, args[2]);
    var ptr: ?[*]u8 = null;
    var len: usize = 0;
    if (zdom_style_get_property(node, prop.ptr, prop.len, &ptr, &len) != 0) return newStr(engine, "");
    defer zdom_string_destroy(ptr, len);
    return newStr(engine, if (ptr != null and len > 0) ptr.?[0..len] else "");
}

fn fnFormSetValue(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const node = box.resolve(args[1]) orelse return zrun_val_undefined();
    const val = getStr(engine, args[2]);
    _ = zdom_form_set_value(box.doc, node, if (val.len == 0) null else val.ptr, val.len);
    return zrun_val_undefined();
}

fn fnFormGetValue(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return newStr(engine, "");
    const box = getDocBox(engine, args[0]) orelse return newStr(engine, "");
    const node = box.resolve(args[1]) orelse return newStr(engine, "");
    return newStr(engine, zdom_form_get_value(box.doc, node).slice());
}

fn fnFormReset(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_undefined();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_undefined();
    const node = box.resolve(args[1]) orelse return zrun_val_undefined();
    zdom_form_reset(box.doc, node);
    return zrun_val_undefined();
}

fn fnAttachShadow(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 3) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const host = box.resolve(args[1]) orelse return zrun_val_null();
    const mode_s = getStr(engine, args[2]);
    const mode: u8 = if (std.mem.eql(u8, mode_s, "closed")) 1 else 0;
    const sr = zdom_attach_shadow(box.doc, host, mode) orelse
        return zrun_throw_error(engine, "NotSupportedError: cannot attach shadow root", 44);
    return retNodeId(box, sr);
}

fn fnGetShadowRoot(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    if (argc < 2) return zrun_val_null();
    const box = getDocBox(engine, args[0]) orelse return zrun_val_null();
    const host = box.resolve(args[1]) orelse return zrun_val_null();
    return retNodeId(box, zdom_get_shadow_root(box.doc, host));
}

fn fnSlotAssignedNodes(engine: *ZRunEngine, _: ?*anyopaque, _: ZRunValue, args: [*]const ZRunValue, argc: usize) callconv(.c) ZRunValue {
    const arr = zrun_new_array(engine);
    if (argc < 3) return arr;
    const box = getDocBox(engine, args[0]) orelse return arr;
    const sr = box.resolve(args[1]) orelse return arr;
    const sl = box.resolve(args[2]) orelse return arr;
    var nodes: ?[*]*ZDomNode = null;
    var len: usize = 0;
    if (zdom_shadow_slot_assigned_nodes(box.doc, sr, sl, &nodes, &len) != 0) return arr;
    defer zdom_node_list_destroy(nodes, len);
    if (nodes) |ptr| {
        for (0..len) |i| {
            _ = zrun_array_push(engine, arr, retNodeId(box, ptr[i]));
        }
    }
    return arr;
}

// --- Embedded Web DOM JS Classes (runs once on plugin init) ---
const dom_bootstrap_js =
    \\(function() {
    \\  const B = globalThis.__zdom;
    \\  delete globalThis.__zdom;
    \\
    \\  class AbortSignal {
    \\    constructor() { this.aborted = false; this._cbs = []; }
    \\    addEventListener(type, fn) { if (type === "abort" && typeof fn === "function") this._cbs.push(fn); }
    \\  }
    \\  class AbortController {
    \\    constructor() { this.signal = new AbortSignal(); }
    \\    abort() {
    \\      if (this.signal.aborted) return;
    \\      this.signal.aborted = true;
    \\      for (let i = 0; i < this.signal._cbs.length; i++) this.signal._cbs[i](new Event("abort"));
    \\    }
    \\  }
    \\
    \\  class Event {
    \\    constructor(type, opts) {
    \\      this.type = String(type);
    \\      this.bubbles = opts && opts.bubbles !== undefined ? !!opts.bubbles : false;
    \\      this.cancelable = opts && opts.cancelable !== undefined ? !!opts.cancelable : false;
    \\      this.composed = opts && opts.composed !== undefined ? !!opts.composed : false;
    \\      this.target = null;
    \\      this.currentTarget = null;
    \\      this.eventPhase = 0;
    \\      this.defaultPrevented = false;
    \\      this.isTrusted = false;
    \\      this.timeStamp = Date.now();
    \\      this._stop = false;
    \\      this._stopImm = false;
    \\      this._passive = false;
    \\    }
    \\    stopPropagation() { this._stop = true; }
    \\    stopImmediatePropagation() { this._stop = true; this._stopImm = true; }
    \\    preventDefault() { if (this.cancelable && !this._passive) this.defaultPrevented = true; }
    \\  }
    \\
    \\  class CustomEvent extends Event {
    \\    constructor(type, opts) {
    \\      super(type, opts);
    \\      this.detail = opts && opts.detail !== undefined ? opts.detail : null;
    \\    }
    \\  }
    \\
    \\  class Node {
    \\    constructor(doc, id) {
    \\      this._doc = doc;
    \\      this._id = id;
    \\      this._listeners = null;
    \\    }
    \\    get ownerDocument() { return this._doc; }
    \\    get nodeType() { return B.nodeKind(this._doc._raw, this._id); }
    \\    get nodeName() {
    \\      const t = this.nodeType;
    \\      if (t === 1) return B.tagName(this._doc._raw, this._id).toUpperCase();
    \\      if (t === 3) return "#text";
    \\      if (t === 8) return "#comment";
    \\      if (t === 9) return "#document";
    \\      return "";
    \\    }
    \\    get parentNode() { return this._doc._wrap(B.parent(this._doc._raw, this._id)); }
    \\    get parentElement() {
    \\      const p = this.parentNode;
    \\      return p && p.nodeType === 1 ? p : null;
    \\    }
    \\    get firstChild() { return this._doc._wrap(B.firstChild(this._doc._raw, this._id)); }
    \\    get lastChild() { return this._doc._wrap(B.lastChild(this._doc._raw, this._id)); }
    \\    get previousSibling() { return this._doc._wrap(B.prevSibling(this._doc._raw, this._id)); }
    \\    get nextSibling() { return this._doc._wrap(B.nextSibling(this._doc._raw, this._id)); }
    \\    get childNodes() {
    \\      const out = [];
    \\      let c = this.firstChild;
    \\      while (c) { out.push(c); c = c.nextSibling; }
    \\      return out;
    \\    }
    \\    get textContent() { return B.getTextContent(this._doc._raw, this._id); }
    \\    set textContent(v) { B.setTextContent(this._doc._raw, this._id, v == null ? "" : String(v)); }
    \\    get nodeValue() { return this.nodeType === 3 || this.nodeType === 8 ? B.nodeData(this._doc._raw, this._id) : null; }
    \\    appendChild(child) {
    \\      if (child instanceof DocumentFragment) {
    \\        const kids = child.childNodes;
    \\        for (let i = 0; i < kids.length; i++) B.appendChild(this._doc._raw, this._id, kids[i]._id);
    \\        return child;
    \\      }
    \\      B.appendChild(this._doc._raw, this._id, child._id);
    \\      return child;
    \\    }
    \\    insertBefore(child, ref) {
    \\      if (child instanceof DocumentFragment) {
    \\        const kids = child.childNodes;
    \\        for (let i = 0; i < kids.length; i++) B.insertBefore(this._doc._raw, this._id, kids[i]._id, ref ? ref._id : 0);
    \\        return child;
    \\      }
    \\      B.insertBefore(this._doc._raw, this._id, child._id, ref ? ref._id : 0);
    \\      return child;
    \\    }
    \\    removeChild(child) {
    \\      B.removeChild(this._doc._raw, this._id, child._id);
    \\      return child;
    \\    }
    \\    remove() {
    \\      const p = this.parentNode;
    \\      if (p) p.removeChild(this);
    \\    }
    \\    cloneNode(deep) {
    \\      return this._doc._wrap(B.cloneNode(this._doc._raw, this._id, !!deep));
    \\    }
    \\    contains(other) {
    \\      let cur = other;
    \\      while (cur) { if (cur === this) return true; cur = cur.parentNode; }
    \\      return false;
    \\    }
    \\    get isConnected() { return B.isConnected(this._doc._raw, this._id); }
    \\    normalize() { B.normalize(this._doc._raw, this._id); }
    \\    replaceChild(nc, oc) { B.replaceChild(this._doc._raw, this._id, nc._id, oc._id); this._doc._notify("childList", this, [nc], [oc]); return oc; }
    \\    compareDocumentPosition(other) { return B.compareDocPos(this._doc._raw, this._id, other._id); }
    \\    addEventListener(type, fn, opts) {
    \\      if (typeof fn !== "function") return;
    \\      const cap = typeof opts === "boolean" ? opts : !!(opts && opts.capture);
    \\      const once = typeof opts === "object" && opts ? !!opts.once : false;
    \\      const passive = typeof opts === "object" && opts ? !!opts.passive : false;
    \\      const signal = typeof opts === "object" && opts ? opts.signal : null;
    \\      if (signal && signal.aborted) return;
    \\      if (!this._listeners) this._listeners = [];
    \\      for (let i = 0; i < this._listeners.length; i++) {
    \\        const l = this._listeners[i];
    \\        if (l.type === type && l.fn === fn && l.cap === cap) return;
    \\      }
    \\      this._listeners.push({ type: String(type), fn, cap, once, passive, signal });
    \\    }
    \\    removeEventListener(type, fn, opts) {
    \\      if (!this._listeners) return;
    \\      const cap = typeof opts === "boolean" ? opts : !!(opts && opts.capture);
    \\      this._listeners = this._listeners.filter((l) => !(l.type === type && l.fn === fn && l.cap === cap));
    \\    }
    \\    dispatchEvent(ev) {
    \\      if (!ev || !ev.type) return true;
    \\      ev.target = this;
    \\      const path = [];
    \\      let cur = this;
    \\      let curTarget = this;
    \\      while (cur) {
    \\        path.push({ node: cur, target: curTarget });
    \\        const p = cur.parentNode;
    \\        if (p) { cur = p; }
    \\        else if (cur._shadowHost && ev.composed) { curTarget = cur._shadowHost; cur = cur._shadowHost; }
    \\        else { cur = null; }
    \\      }
    \\      if (path.length > 0 && path[path.length - 1].node === globalThis.document && globalThis._winTarget) {
    \\        path.push({ node: globalThis._winTarget, target: curTarget });
    \\      }
    \\      const run = (entry, phase, filter) => {
    \\        const node = entry.node;
    \\        if (!node._listeners) return;
    \\        const snap = node._listeners.slice();
    \\        try { ev.target = entry.target; ev.currentTarget = node; } catch (_) {}
    \\        ev.eventPhase = phase;
    \\        ev._stopImm = false;
    \\        for (let i = 0; i < snap.length; i++) {
    \\          if (ev._stopImm) break;
    \\          const l = snap[i];
    \\          if (l.signal && l.signal.aborted) { node.removeEventListener(l.type, l.fn, l.cap); continue; }
    \\          if (l.type !== ev.type) continue;
    \\          if (filter === 1 && !l.cap) continue;
    \\          if (filter === 3 && l.cap) continue;
    \\          if (l.once) node.removeEventListener(l.type, l.fn, l.cap);
    \\          const prevP = ev._passive;
    \\          ev._passive = !!l.passive;
    \\          l.fn.call(node, ev);
    \\          ev._passive = prevP;
    \\        }
    \\      };
    \\      for (let i = path.length - 1; i >= 1 && !ev._stop; i--) run(path[i], 1, 1);
    \\      if (!ev._stop) run(path[0], 2, 2);
    \\      if (ev.bubbles) {
    \\        for (let i = 1; i < path.length && !ev._stop; i++) run(path[i], 3, 3);
    \\      }
    \\      try { ev.currentTarget = null; } catch (_) {}
    \\      ev.eventPhase = 0;
    \\      return !ev.defaultPrevented;
    \\    }
    \\  }
    \\  Node.ELEMENT_NODE = 1;
    \\  Node.TEXT_NODE = 3;
    \\  Node.COMMENT_NODE = 8;
    \\  Node.DOCUMENT_NODE = 9;
    \\  Node.DOCUMENT_FRAGMENT_NODE = 11;
    \\
    \\  class Element extends Node {
    \\    get tagName() { return B.tagName(this._doc._raw, this._id).toUpperCase(); }
    \\    get id() { return B.getAttr(this._doc._raw, this._id, "id") || ""; }
    \\    set id(v) { B.setAttr(this._doc._raw, this._id, "id", String(v)); }
    \\    get className() { return B.getAttr(this._doc._raw, this._id, "class") || ""; }
    \\    set className(v) { B.setAttr(this._doc._raw, this._id, "class", String(v)); }
    \\    get classList() {
    \\      const el = this;
    \\      return {
    \\        contains(c) { return B.classContains(el._doc._raw, el._id, String(c)); },
    \\        add(...cs) { for (const c of cs) if (c) B.classAdd(el._doc._raw, el._id, String(c)); },
    \\        remove(...cs) { for (const c of cs) if (c) B.classRemove(el._doc._raw, el._id, String(c)); },
    \\        toggle(c) { return B.classToggle(el._doc._raw, el._id, String(c)); },
    \\      };
    \\    }
    \\    get children() { return this.childNodes.filter((n) => n.nodeType === 1); }
    \\    get firstElementChild() { let c = this.firstChild; while (c && c.nodeType !== 1) c = c.nextSibling; return c; }
    \\    get nextElementSibling() { let s = this.nextSibling; while (s && s.nodeType !== 1) s = s.nextSibling; return s; }
    \\    get previousElementSibling() { let s = this.previousSibling; while (s && s.nodeType !== 1) s = s.previousSibling; return s; }
    \\    getAttribute(n) { return B.getAttr(this._doc._raw, this._id, String(n)); }
    \\    setAttribute(n, v) {
    \\      const oldVal = B.getAttr(this._doc._raw, this._id, String(n));
    \\      B.setAttr(this._doc._raw, this._id, String(n), String(v));
    \\      this._doc._notify("attributes", this, [], [], String(n), oldVal);
    \\    }
    \\    removeAttribute(n) {
    \\      const oldVal = B.getAttr(this._doc._raw, this._id, String(n));
    \\      B.removeAttr(this._doc._raw, this._id, String(n));
    \\      this._doc._notify("attributes", this, [], [], String(n), oldVal);
    \\    }
    \\    hasAttribute(n) { return B.getAttr(this._doc._raw, this._id, String(n)) !== null; }
    \\    get style() {
    \\      const el = this;
    \\      return {
    \\        setProperty(p, v, prio) { B.styleSetProp(el._doc._raw, el._id, String(p), String(v), prio === "important"); el._doc._notify("attributes", el, [], [], "style", null); },
    \\        removeProperty(p) { const ok = B.styleRemoveProp(el._doc._raw, el._id, String(p)); if (ok) el._doc._notify("attributes", el, [], [], "style", null); return ok ? "" : ""; },
    \\        getPropertyValue(p) { return B.styleGetProp(el._doc._raw, el._id, String(p)); },
    \\        get cssText() { return B.getAttr(el._doc._raw, el._id, "style") || ""; },
    \\        set cssText(v) { el.setAttribute("style", String(v)); },
    \\        get color() { return B.styleGetProp(el._doc._raw, el._id, "color"); },
    \\        set color(v) { B.styleSetProp(el._doc._raw, el._id, "color", String(v), false); },
    \\        get backgroundColor() { return B.styleGetProp(el._doc._raw, el._id, "background-color"); },
    \\        set backgroundColor(v) { B.styleSetProp(el._doc._raw, el._id, "background-color", String(v), false); },
    \\        get width() { return B.styleGetProp(el._doc._raw, el._id, "width"); },
    \\        set width(v) { B.styleSetProp(el._doc._raw, el._id, "width", String(v), false); },
    \\        get height() { return B.styleGetProp(el._doc._raw, el._id, "height"); },
    \\        set height(v) { B.styleSetProp(el._doc._raw, el._id, "height", String(v), false); },
    \\        get display() { return B.styleGetProp(el._doc._raw, el._id, "display"); },
    \\        set display(v) { B.styleSetProp(el._doc._raw, el._id, "display", String(v), false); },
    \\        get fontSize() { return B.styleGetProp(el._doc._raw, el._id, "font-size"); },
    \\        set fontSize(v) { B.styleSetProp(el._doc._raw, el._id, "font-size", String(v), false); },
    \\      };
    \\    }
    \\    focus() { B.setFocus(this._doc._raw, this._id); }
    \\    blur() { B.setFocus(this._doc._raw, 0); }
    \\    get value() { return B.formGetValue(this._doc._raw, this._id); }
    \\    set value(v) { B.formSetValue(this._doc._raw, this._id, String(v)); }
    \\    get checked() { return B.hasState(this._doc._raw, this._id, 8); }
    \\    set checked(v) { B.setState(this._doc._raw, this._id, 8, !!v); }
    \\    get disabled() { return B.hasState(this._doc._raw, this._id, 16) || this.hasAttribute("disabled"); }
    \\    set disabled(v) { B.setState(this._doc._raw, this._id, 16, !!v); }
    \\    reset() { B.formReset(this._doc._raw, this._id); }
    \\    attachShadow(init) {
    \\      const mode = init && init.mode === "closed" ? "closed" : "open";
    \\      const id = B.attachShadow(this._doc._raw, this._id, mode);
    \\      const sr = this._doc._wrap(id);
    \\      sr._shadowHost = this;
    \\      sr.mode = mode;
    \\      sr.host = this;
    \\      return sr;
    \\    }
    \\    get shadowRoot() { return this._doc._wrap(B.getShadowRoot(this._doc._raw, this._id)); }
    \\    assignedNodes() {
    \\      let r = this;
    \\      while (r && !r._shadowHost) r = r.parentNode;
    \\      if (!r) return [];
    \\      return B.slotAssignedNodes(this._doc._raw, r._id, this._id).map((id) => this._doc._wrap(id));
    \\    }
    \\    matches(sel) { return B.matches(this._doc._raw, this._id, String(sel)); }
    \\    closest(sel) { return this._doc._wrap(B.closest(this._doc._raw, this._id, String(sel))); }
    \\    querySelector(sel) { return this._doc._wrap(B.querySelector(this._doc._raw, this._id, String(sel))); }
    \\    querySelectorAll(sel) { return B.querySelectorAll(this._doc._raw, this._id, String(sel)).map((id) => this._doc._wrap(id)); }
    \\    getElementsByTagName(tag) { return this.querySelectorAll(String(tag)); }
    \\    getElementsByClassName(cls) {
    \\      const parts = String(cls).trim().split(/\s+/).filter(Boolean);
    \\      return parts.length ? this.querySelectorAll("." + parts.join(".")) : [];
    \\    }
    \\    get innerHTML() { return B.getInnerHtml(this._doc._raw, this._id); }
    \\    set innerHTML(v) { B.setInnerHtml(this._doc._raw, this._id, v == null ? "" : String(v)); this._doc._notify("childList", this, this.childNodes, []); }
    \\    get outerHTML() { return B.getOuterHtml(this._doc._raw, this._id); }
    \\    insertAdjacentHTML(pos, html) { B.insertAdjacentHTML(this._doc._raw, this._id, String(pos), String(html)); }
    \\  }
    \\
    \\  class HTMLElement extends Element {}
    \\
    \\  class DocumentFragment extends Node {
    \\    constructor(doc) {
    \\      super(doc, B.createFragment(doc._raw));
    \\    }
    \\    get nodeType() { return 11; }
    \\    get nodeName() { return "#document-fragment"; }
    \\  }
    \\
    \\  class MutationObserver {
    \\    constructor(cb) { this._cb = cb; this._regs = []; this._queue = []; }
    \\    observe(target, opts) {
    \\      const o = Object.assign({ childList: false, attributes: false, characterData: false, subtree: false, attributeOldValue: false, attributeFilter: null }, opts || {});
    \\      if (o.attributeOldValue || o.attributeFilter) o.attributes = true;
    \\      const doc = target._doc || target;
    \\      if (!doc._observers) doc._observers = [];
    \\      if (doc._observers.indexOf(this) === -1) doc._observers.push(this);
    \\      this._regs = this._regs.filter((r) => r.target !== target);
    \\      this._regs.push({ target, opts: o, doc });
    \\    }
    \\    disconnect() {
    \\      for (let i = 0; i < this._regs.length; i++) {
    \\        const d = this._regs[i].doc;
    \\        if (d && d._observers) d._observers = d._observers.filter((x) => x !== this);
    \\      }
    \\      this._regs = [];
    \\      this._queue = [];
    \\    }
    \\    takeRecords() { const out = this._queue.slice(); this._queue = []; return out; }
    \\    _deliver() {
    \\      if (this._queue.length === 0) return;
    \\      const recs = this.takeRecords();
    \\      if (typeof this._cb === "function") this._cb(recs, this);
    \\    }
    \\  }
    \\
    \\  class Range {
    \\    constructor(doc) { this._doc = doc; this.startContainer = doc; this.startOffset = 0; this.endContainer = doc; this.endOffset = 0; }
    \\    get collapsed() { return this.startContainer === this.endContainer && this.startOffset === this.endOffset; }
    \\    setStart(n, o) { this.startContainer = n; this.startOffset = o; }
    \\    setEnd(n, o) { this.endContainer = n; this.endOffset = o; }
    \\    collapse(toStart) { if (toStart) { this.endContainer = this.startContainer; this.endOffset = this.startOffset; } else { this.startContainer = this.endContainer; this.startOffset = this.endOffset; } }
    \\    selectNodeContents(n) { this.startContainer = n; this.startOffset = 0; this.endContainer = n; this.endOffset = n.childNodes.length; }
    \\    cloneContents() {
    \\      const f = this._doc.createDocumentFragment();
    \\      const kids = this.startContainer.childNodes;
    \\      for (let i = this.startOffset; i < this.endOffset && i < kids.length; i++) f.appendChild(kids[i].cloneNode(true));
    \\      return f;
    \\    }
    \\    extractContents() {
    \\      const f = this._doc.createDocumentFragment();
    \\      const kids = this.startContainer.childNodes;
    \\      for (let i = this.startOffset; i < this.endOffset && i < kids.length; i++) f.appendChild(kids[i]);
    \\      this.collapse(true);
    \\      return f;
    \\    }
    \\    deleteContents() {
    \\      const kids = this.startContainer.childNodes;
    \\      for (let i = this.startOffset; i < this.endOffset && i < kids.length; i++) this.startContainer.removeChild(kids[i]);
    \\      this.collapse(true);
    \\    }
    \\    toString() {
    \\      const kids = this.startContainer.childNodes;
    \\      let s = "";
    \\      for (let i = this.startOffset; i < this.endOffset && i < kids.length; i++) s += kids[i].textContent;
    \\      return s;
    \\    }
    \\  }
    \\
    \\  class Document extends Node {
    \\    constructor(raw) {
    \\      super(null, 0);
    \\      this._raw = raw;
    \\      this._doc = this;
    \\      this._cache = new Map();
    \\      this._id = B.docRoot(raw);
    \\      this._readyState = "complete";
    \\      this._observers = [];
    \\      this._cache.set(this._id, this);
    \\    }
    \\    _notify(type, target, added, removed, attrName, oldValue) {
    \\      if (!this._observers || this._observers.length === 0) return;
    \\      for (let oi = 0; oi < this._observers.length; oi++) {
    \\        const obs = this._observers[oi];
    \\        let matched = false;
    \\        let wantOld = false;
    \\        for (let ri = 0; ri < obs._regs.length; ri++) {
    \\          const r = obs._regs[ri];
    \\          if (type === "childList" && !r.opts.childList) continue;
    \\          if (type === "attributes") {
    \\            if (!r.opts.attributes) continue;
    \\            if (r.opts.attributeFilter && r.opts.attributeFilter.indexOf(attrName) === -1) continue;
    \\          }
    \\          if (type === "characterData" && !r.opts.characterData) continue;
    \\          if (r.target === target || (r.opts.subtree && r.target.contains(target))) {
    \\            matched = true;
    \\            if (r.opts.attributeOldValue) wantOld = true;
    \\          }
    \\        }
    \\        if (matched) {
    \\          obs._queue.push({ type, target, addedNodes: added || [], removedNodes: removed || [], attributeName: attrName || null, oldValue: wantOld ? oldValue : null });
    \\          obs._deliver();
    \\        }
    \\      }
    \\    }
    \\    _wrap(id) {
    \\      if (!id) return null;
    \\      let existing = this._cache.get(id);
    \\      if (existing) return existing;
    \\      const k = B.nodeKind(this._raw, id);
    \\      const obj = k === 1 ? new HTMLElement(this, id) : new Node(this, id);
    \\      this._cache.set(id, obj);
    \\      return obj;
    \\    }
    \\    get documentElement() { return this._wrap(B.docHtml(this._raw)); }
    \\    get head() { return this._wrap(B.docHead(this._raw)); }
    \\    get body() { return this._wrap(B.docBody(this._raw)); }
    \\    get activeElement() { return this._wrap(B.activeElement(this._raw)); }
    \\    get defaultView() { return globalThis.window; }
    \\    get readyState() { return this._readyState; }
    \\    get location() { return globalThis.location; }
    \\    getElementById(id) { return this._wrap(B.getById(this._raw, String(id))); }
    \\    querySelector(sel) { return this._wrap(B.querySelector(this._raw, this._id, String(sel))); }
    \\    querySelectorAll(sel) { return B.querySelectorAll(this._raw, this._id, String(sel)).map((id) => this._wrap(id)); }
    \\    getElementsByTagName(tag) { return this.querySelectorAll(String(tag)); }
    \\    getElementsByClassName(cls) {
    \\      const parts = String(cls).trim().split(/\s+/).filter(Boolean);
    \\      return parts.length ? this.querySelectorAll("." + parts.join(".")) : [];
    \\    }
    \\    createElement(tag) { return this._wrap(B.createElement(this._raw, String(tag).toLowerCase())); }
    \\    createTextNode(txt) { return this._wrap(B.createText(this._raw, String(txt))); }
    \\    createComment(txt) { return this._wrap(B.createComment(this._raw, String(txt))); }
    \\    createDocumentFragment() { return new DocumentFragment(this); }
    \\    createRange() { return new Range(this); }
    \\    createEvent() {
    \\      const ev = new Event("");
    \\      ev.initEvent = function (type, bubbles, cancelable) {
    \\        this.type = String(type);
    \\        this.bubbles = !!bubbles;
    \\        this.cancelable = !!cancelable;
    \\      };
    \\      return ev;
    \\    }
    \\    addStylesheet(css) { B.addStylesheet(this._raw, String(css)); }
    \\    toString() { return B.serializeDoc(this._raw); }
    \\  }
    \\
    \\  function getComputedStyle(el) {
    \\    if (!el || !el._doc) return { getPropertyValue() { return ""; } };
    \\    const get = (p) => B.getComputedProp(el._doc._raw, el._id, String(p));
    \\    return {
    \\      getPropertyValue: get,
    \\      get color() { return get("color"); },
    \\      get backgroundColor() { return get("background-color"); },
    \\      get width() { return get("width"); },
    \\      get height() { return get("height"); },
    \\      get display() { return get("display"); },
    \\      get fontSize() { return get("font-size"); },
    \\    };
    \\  }
    \\
    \\  class DOMParser {
    \\    parseFromString(html) { return new Document(B.parse(String(html))); }
    \\  }
    \\
    \\  class DOMSandbox {
    \\    constructor(html, opts) {
    \\      this._raw = B.sbCreate(String(html || ""));
    \\      this._destroyed = false;
    \\      const o = opts || {};
    \\      if (o.url) {
    \\        B.sbSetGlobalJson(this._raw, "__zsb_url", JSON.stringify(String(o.url)));
    \\        B.sbExec(this._raw, "(function(){ const u = globalThis.__zsb_url; delete globalThis.__zsb_url; globalThis.location.href = u; })();");
    \\      }
    \\      if (o.css) {
    \\        B.sbSetGlobalJson(this._raw, "__zsb_css", JSON.stringify(String(o.css)));
    \\        B.sbExec(this._raw, "(function(){ const c = globalThis.__zsb_css; delete globalThis.__zsb_css; document.addStylesheet(c); })();");
    \\      }
    \\      if (o.globals && typeof o.globals === "object") {
    \\        const keys = Object.keys(o.globals);
    \\        for (let i = 0; i < keys.length; i++) {
    \\          B.sbSetGlobalJson(this._raw, keys[i], JSON.stringify(o.globals[keys[i]]));
    \\        }
    \\      }
    \\      if (o.runScripts === true) {
    \\        B.sbExec(this._raw, "document._readyState = 'loading';");
    \\        const scripts = this.eval("document.querySelectorAll('script').map((s) => s.textContent)");
    \\        if (Array.isArray(scripts)) {
    \\          for (let i = 0; i < scripts.length; i++) {
    \\            if (scripts[i]) B.sbExec(this._raw, scripts[i]);
    \\          }
    \\        }
    \\        B.sbExec(this._raw, "(function(){ document._readyState = 'interactive'; document.dispatchEvent(new Event('readystatechange')); document.dispatchEvent(new Event('DOMContentLoaded', { bubbles: true })); document._readyState = 'complete'; document.dispatchEvent(new Event('readystatechange')); const le = new Event('load'); window.dispatchEvent(le); if (typeof window.onload === 'function') window.onload(le); })();");
    \\      }
    \\    }
    \\    exec(code) {
    \\      if (this._destroyed) throw new Error("z-dom: sandbox has been destroyed");
    \\      B.sbExec(this._raw, String(code));
    \\    }
    \\    eval(expr) {
    \\      if (this._destroyed) throw new Error("z-dom: sandbox has been destroyed");
    \\      const raw = B.sbEvalJson(this._raw, String(expr));
    \\      if (raw === "undefined") return undefined;
    \\      return JSON.parse(raw);
    \\    }
    \\    setGlobal(name, value) {
    \\      if (this._destroyed) throw new Error("z-dom: sandbox has been destroyed");
    \\      B.sbSetGlobalJson(this._raw, String(name), JSON.stringify(value));
    \\    }
    \\    html() {
    \\      return this.eval("document.toString()");
    \\    }
    \\    getComputedStyle(selector, prop) {
    \\      B.sbSetGlobalJson(this._raw, "__zsb_sel", JSON.stringify(String(selector)));
    \\      B.sbSetGlobalJson(this._raw, "__zsb_prop", JSON.stringify(String(prop)));
    \\      return this.eval("(function(){ const el = document.querySelector(globalThis.__zsb_sel); const p = globalThis.__zsb_prop; delete globalThis.__zsb_sel; delete globalThis.__zsb_prop; return el ? getComputedStyle(el).getPropertyValue(p) : ''; })()");
    \\    }
    \\    destroy() {
    \\      if (!this._destroyed) {
    \\        this._destroyed = true;
    \\        B.sbDestroy(this._raw);
    \\      }
    \\    }
    \\  }
    \\
    \\  const DOM = {
    \\    parse(html) { return new Document(B.parse(String(html))); },
    \\    mount(html) {
    \\      const doc = new Document(B.parse(String(html)));
    \\      globalThis.document = doc;
    \\      globalThis.window = globalThis;
    \\      const winTarget = new Node(doc, 0);
    \\      globalThis._winTarget = winTarget;
    \\      globalThis.addEventListener = function(t, f, o) { winTarget.addEventListener(t, f, o); };
    \\      globalThis.removeEventListener = function(t, f, o) { winTarget.removeEventListener(t, f, o); };
    \\      globalThis.dispatchEvent = function(e) { return winTarget.dispatchEvent(e); };
    \\      if (!globalThis.location) {
    \\        globalThis.location = { href: "about:blank", protocol: "about:", host: "", hostname: "", pathname: "blank", search: "", hash: "" };
    \\      }
    \\      if (!globalThis.navigator) {
    \\        globalThis.navigator = { userAgent: "z-dom/1.0.0" };
    \\      }
    \\      return doc;
    \\    },
    \\    createSandbox(html, opts) { return new DOMSandbox(html, opts); },
    \\  };
    \\
    \\  globalThis.AbortSignal = AbortSignal;
    \\  globalThis.AbortController = AbortController;
    \\  globalThis.Event = Event;
    \\  globalThis.CustomEvent = CustomEvent;
    \\  globalThis.MutationObserver = MutationObserver;
    \\  globalThis.Range = Range;
    \\  globalThis.Node = Node;
    \\  globalThis.Element = Element;
    \\  globalThis.HTMLElement = HTMLElement;
    \\  globalThis.DocumentFragment = DocumentFragment;
    \\  globalThis.Document = Document;
    \\  globalThis.DOMParser = DOMParser;
    \\  globalThis.getComputedStyle = getComputedStyle;
    \\  globalThis.DOM = DOM;
    \\})();
;

fn regFn(engine: *ZRunEngine, obj: ZRunValue, name: []const u8, arity: u16, f: ZRunNativeFn) void {
    const fn_val = zrun_new_function(engine, name.ptr, name.len, arity, f, null);
    _ = zrun_set_prop(engine, obj, name.ptr, name.len, fn_val);
}

pub export fn zrun_plugin_dom_init(engine: *ZRunEngine) callconv(.c) c_int {
    if (zrun_abi_version() != 1) return 1;
    if (zdom_abi_version() != 1) return 1;

    const bridge = zrun_new_object(engine);
    regFn(engine, bridge, "parse", 1, fnParse);
    regFn(engine, bridge, "docRoot", 1, fnDocRoot);
    regFn(engine, bridge, "docHtml", 1, fnDocHtml);
    regFn(engine, bridge, "docHead", 1, fnDocHead);
    regFn(engine, bridge, "docBody", 1, fnDocBody);
    regFn(engine, bridge, "getById", 2, fnGetById);
    regFn(engine, bridge, "querySelector", 3, fnQuerySelector);
    regFn(engine, bridge, "querySelectorAll", 3, fnQuerySelectorAll);
    regFn(engine, bridge, "matches", 3, fnMatches);
    regFn(engine, bridge, "closest", 3, fnClosest);
    regFn(engine, bridge, "nodeKind", 2, fnNodeKind);
    regFn(engine, bridge, "tagName", 2, fnTagName);
    regFn(engine, bridge, "nodeData", 2, fnNodeData);
    regFn(engine, bridge, "parent", 2, fnParent);
    regFn(engine, bridge, "firstChild", 2, fnFirstChild);
    regFn(engine, bridge, "lastChild", 2, fnLastChild);
    regFn(engine, bridge, "prevSibling", 2, fnPrevSibling);
    regFn(engine, bridge, "nextSibling", 2, fnNextSibling);
    regFn(engine, bridge, "getAttr", 3, fnGetAttr);
    regFn(engine, bridge, "setAttr", 4, fnSetAttr);
    regFn(engine, bridge, "removeAttr", 3, fnRemoveAttr);
    regFn(engine, bridge, "classContains", 3, fnClassContains);
    regFn(engine, bridge, "classAdd", 3, fnClassAdd);
    regFn(engine, bridge, "classRemove", 3, fnClassRemove);
    regFn(engine, bridge, "classToggle", 3, fnClassToggle);
    regFn(engine, bridge, "createElement", 2, fnCreateElement);
    regFn(engine, bridge, "createText", 2, fnCreateText);
    regFn(engine, bridge, "cloneNode", 3, fnCloneNode);
    regFn(engine, bridge, "appendChild", 3, fnAppendChild);
    regFn(engine, bridge, "insertBefore", 4, fnInsertBefore);
    regFn(engine, bridge, "removeChild", 3, fnRemoveChild);
    regFn(engine, bridge, "getOuterHtml", 2, fnGetOuterHtml);
    regFn(engine, bridge, "getInnerHtml", 2, fnGetInnerHtml);
    regFn(engine, bridge, "setInnerHtml", 3, fnSetInnerHtml);
    regFn(engine, bridge, "getTextContent", 2, fnGetTextContent);
    regFn(engine, bridge, "setTextContent", 3, fnSetTextContent);
    regFn(engine, bridge, "serializeDoc", 1, fnSerializeDoc);
    regFn(engine, bridge, "addStylesheet", 2, fnAddStylesheet);
    regFn(engine, bridge, "getComputedProp", 3, fnGetComputedProp);
    regFn(engine, bridge, "sbCreate", 1, fnSbCreate);
    regFn(engine, bridge, "sbExec", 2, fnSbExec);
    regFn(engine, bridge, "sbEvalJson", 2, fnSbEvalJson);
    regFn(engine, bridge, "sbSetGlobalJson", 3, fnSbSetGlobalJson);
    regFn(engine, bridge, "sbDestroy", 1, fnSbDestroy);
    regFn(engine, bridge, "createComment", 2, fnCreateComment);
    regFn(engine, bridge, "createFragment", 1, fnCreateFragment);
    regFn(engine, bridge, "replaceChild", 4, fnReplaceChild);
    regFn(engine, bridge, "insertAdjacentHTML", 4, fnInsertAdjacentHtml);
    regFn(engine, bridge, "normalize", 2, fnNormalize);
    regFn(engine, bridge, "isConnected", 2, fnIsConnected);
    regFn(engine, bridge, "compareDocPos", 3, fnCompareDocPos);
    regFn(engine, bridge, "setState", 4, fnSetState);
    regFn(engine, bridge, "hasState", 3, fnHasState);
    regFn(engine, bridge, "setFocus", 2, fnSetFocus);
    regFn(engine, bridge, "activeElement", 1, fnActiveElement);
    regFn(engine, bridge, "styleSetProp", 5, fnStyleSetProp);
    regFn(engine, bridge, "styleRemoveProp", 3, fnStyleRemoveProp);
    regFn(engine, bridge, "styleGetProp", 3, fnStyleGetProp);
    regFn(engine, bridge, "formSetValue", 3, fnFormSetValue);
    regFn(engine, bridge, "formGetValue", 2, fnFormGetValue);
    regFn(engine, bridge, "formReset", 2, fnFormReset);
    regFn(engine, bridge, "attachShadow", 3, fnAttachShadow);
    regFn(engine, bridge, "getShadowRoot", 2, fnGetShadowRoot);
    regFn(engine, bridge, "slotAssignedNodes", 3, fnSlotAssignedNodes);

    if (zrun_define_global(engine, "__zdom", 6, bridge) != 0) return 1;
    if (zrun_eval(engine, dom_bootstrap_js.ptr, dom_bootstrap_js.len, false) != 0) return 1;
    return 0;
}
