//! Lightweight no-regex stub for `z-run -Dregex=false`.
//!
//! Drop-in replacement for `@import("zregex")` with zero external libraries,
//! zero Unicode UCD tables, and zero regex/JIT engine (~1.6 MB smaller binary).
//!
//! - `String.prototype.replace/replaceAll/split` with plain strings keep working
//!   via the pure-Zig `Subject` implementation.
//! - `z-lexer` keeps full ASCII + Latin-1 identifier support and all 17 Unicode
//!   `Zs` whitespace characters.
//! - Any JS RegExp compilation (`/foo/`, `new RegExp(...)`, `str.match(...)`,
//!   `str.search(...)`) fails cleanly with `error.UnsupportedFeature` (surfaced
//!   as a catchable JS `SyntaxError`).

const std = @import("std");
const Allocator = std.mem.Allocator;

pub const version = "0.0.0-stub";

pub const NamedGroup = struct {
    name: []const u8,
    index: u16,
};

pub const CompileOptions = struct {
    case_insensitive: bool = false,
    multiline: bool = false,
    dot_all: bool = false,
    sticky: bool = false,
    unicode: bool = false,
    v: bool = false,
    possessive: bool = false,
};

pub const Mode = enum {
    code_unit,
    code_point,
};

pub const Decoded = struct {
    value: u32,
    pos: usize,
    invalid: bool = false,
};

pub const IndexError = error{InvalidIndex};

pub const Subject = union(enum) {
    wtf8: []const u8,
    utf16: []const u16,

    pub fn len(self: Subject) usize {
        return switch (self) {
            inline else => |s| s.len,
        };
    }

    pub fn isPosition(self: Subject, i: usize) bool {
        return switch (self) {
            .utf16 => |s| i <= s.len,
            .wtf8 => |s| wtf8IsPosition(s, i),
        };
    }

    pub fn decodeAt(self: Subject, mode: Mode, i: usize) ?Decoded {
        return switch (self) {
            .utf16 => |s| utf16DecodeAt(s, mode, i),
            .wtf8 => |s| wtf8DecodeAt(s, mode, i),
        };
    }

    pub fn decodeBefore(self: Subject, mode: Mode, i: usize) ?Decoded {
        return switch (self) {
            .utf16 => |s| utf16DecodeBefore(s, mode, i),
            .wtf8 => |s| wtf8DecodeBefore(s, mode, i),
        };
    }

    pub fn charStart(self: Subject, mode: Mode, i: usize) usize {
        if (mode != .code_point) return i;
        return switch (self) {
            .utf16 => |s| if (i > 0 and i < s.len and isTrail(s[i]) and isLead(s[i - 1])) i - 1 else i,
            .wtf8 => |s| if (midOf(s, i) != null) i - 2 else i,
        };
    }

    pub fn advanceIndex(self: Subject, mode: Mode, i: usize) usize {
        if (i >= self.len()) return i + 1;
        return self.decodeAt(mode, i).?.pos;
    }
};

fn isLead(u: u32) bool {
    return u >= 0xD800 and u <= 0xDBFF;
}

fn isTrail(u: u32) bool {
    return u >= 0xDC00 and u <= 0xDFFF;
}

fn combine(lead: u32, trail: u32) u32 {
    return 0x10000 + ((lead - 0xD800) << 10) + (trail - 0xDC00);
}

fn utf16DecodeAt(s: []const u16, mode: Mode, i: usize) ?Decoded {
    if (i >= s.len) return null;
    const u: u32 = s[i];
    if (mode == .code_point and isLead(u) and i + 1 < s.len and isTrail(s[i + 1]))
        return .{ .value = combine(u, s[i + 1]), .pos = i + 2 };
    return .{ .value = u, .pos = i + 1 };
}

fn utf16DecodeBefore(s: []const u16, mode: Mode, i: usize) ?Decoded {
    if (i == 0 or i > s.len) return null;
    const u: u32 = s[i - 1];
    if (mode == .code_point and isTrail(u) and i >= 2 and isLead(s[i - 2]))
        return .{ .value = combine(s[i - 2], u), .pos = i - 2 };
    return .{ .value = u, .pos = i - 1 };
}

const Seq = struct { cp: u21, len: u3 };

fn seqAt(s: []const u8, i: usize) ?Seq {
    if (i >= s.len) return null;
    const n = std.unicode.utf8ByteSequenceLength(s[i]) catch return null;
    if (i + n > s.len) return null;
    const bytes = s[i..][0..n];
    if (std.unicode.utf8Decode(bytes)) |cp| return .{ .cp = cp, .len = n } else |_| {}
    if (n == 3 and bytes[0] == 0xED and bytes[1] >= 0xA0 and bytes[1] <= 0xBF and bytes[2] & 0xC0 == 0x80) {
        const cp: u21 = (@as(u21, bytes[0] & 0x0F) << 12) | (@as(u21, bytes[1] & 0x3F) << 6) | (bytes[2] & 0x3F);
        return .{ .cp = cp, .len = 3 };
    }
    return null;
}

fn midOf(s: []const u8, i: usize) ?u21 {
    if (i < 2 or i >= s.len or s[i] & 0xC0 != 0x80) return null;
    const seq = seqAt(s, i - 2) orelse return null;
    return if (seq.len == 4) seq.cp else null;
}

fn leadOf(cp: u32) u32 {
    return 0xD800 + ((cp - 0x10000) >> 10);
}

fn trailOf(cp: u32) u32 {
    return 0xDC00 + ((cp - 0x10000) & 0x3FF);
}

fn wtf8IsPosition(s: []const u8, i: usize) bool {
    if (i > s.len) return false;
    if (i == s.len) return true;
    if (s[i] & 0xC0 != 0x80) return true;
    var k: usize = 1;
    while (k <= 3 and k <= i) : (k += 1) {
        if (seqAt(s, i - k)) |seq| {
            if (seq.len > k) return k == 2 and seq.len == 4;
        }
    }
    return true;
}

fn wtf8DecodeAt(s: []const u8, mode: Mode, i: usize) ?Decoded {
    if (i >= s.len) return null;
    if (s[i] < 0x80) return .{ .value = s[i], .pos = i + 1 };
    if (midOf(s, i)) |cp| return .{ .value = trailOf(cp), .pos = i + 2 };
    const seq = seqAt(s, i) orelse return .{ .value = s[i], .pos = i + 1, .invalid = true };
    if (seq.len == 4 and mode == .code_unit) return .{ .value = leadOf(seq.cp), .pos = i + 2 };
    return .{ .value = seq.cp, .pos = i + seq.len };
}

fn wtf8DecodeBefore(s: []const u8, mode: Mode, i: usize) ?Decoded {
    if (i == 0 or i > s.len) return null;
    if (midOf(s, i)) |cp| return .{ .value = leadOf(cp), .pos = i - 2 };
    if (s[i - 1] < 0x80) return .{ .value = s[i - 1], .pos = i - 1 };
    var k: usize = 1;
    while (k <= 4 and k <= i) : (k += 1) {
        if (seqAt(s, i - k)) |seq| {
            if (seq.len != k) break;
            if (seq.len == 4 and mode == .code_unit) return .{ .value = trailOf(seq.cp), .pos = i - 2 };
            return .{ .value = seq.cp, .pos = i - k };
        }
        if (s[i - k] & 0xC0 != 0x80) break;
    }
    return .{ .value = s[i - 1], .pos = i - 1, .invalid = true };
}

pub const Scratch = struct {
    pub fn init(_: Allocator) Scratch {
        return .{};
    }

    pub fn deinit(_: *Scratch) void {}
};

pub const ExecLimits = struct {
    max_steps: usize = 1_000_000,
    max_backtrack_stack_bytes: usize = 64 << 20,
    max_memo_bytes: usize = 1 << 20,
};

pub const ExecError = error{
    OutOfMemory,
    UnknownOpcode,
    UnexpectedEndOfBytecode,
    StepLimitExceeded,
    InvalidCharSet,
    BacktrackStackExhausted,
    InvalidIndex,
    SlotsTooSmall,
};

pub const RegexError = ExecError || error{
    InvalidSyntax,
    IncompatibleFlags,
    UnsupportedFeature,
    TierUnavailable,
    RecursionLimitExceeded,
    UnresolvedLabels,
    BufferTooSmall,
};

pub const MatchSlots = struct {
    slots: []?usize,
};

pub const Capture = struct {
    start: ?usize = null,
    end: ?usize = null,

    pub fn isValid(self: Capture) bool {
        return self.start != null and self.end != null;
    }

    pub fn len(self: Capture) usize {
        if (!self.isValid()) return 0;
        return self.end.? - self.start.?;
    }
};

pub const CaptureIndices = struct {
    start: usize,
    end: usize,
};

pub const MatchResult = struct {
    matched: bool,
    start: usize,
    end: usize,
    captures: []Capture,
    allocator: Allocator,
    named_groups: []const NamedGroup = &.{},

    pub fn deinit(self: MatchResult) void {
        self.allocator.free(self.captures);
    }

    pub fn group(self: MatchResult, input: []const u8) []const u8 {
        if (!self.matched) return "";
        return input[self.start..self.end];
    }

    pub fn getCapture(self: MatchResult, index: usize, input: []const u8) ?[]const u8 {
        if (!self.matched or index >= self.captures.len) return null;
        const cap = self.captures[index];
        if (!cap.isValid()) return null;
        return input[cap.start.?..cap.end.?];
    }

    pub fn getNamedCapture(self: MatchResult, name: []const u8, input: []const u8) ?[]const u8 {
        for (self.named_groups) |ng| {
            if (std.mem.eql(u8, ng.name, name)) {
                if (self.getCapture(ng.index, input)) |value| return value;
            }
        }
        return null;
    }

    pub fn getCaptureIndices(self: MatchResult, index: usize) ?CaptureIndices {
        if (!self.matched or index >= self.captures.len) return null;
        const cap = self.captures[index];
        if (!cap.isValid()) return null;
        return .{ .start = cap.start.?, .end = cap.end.? };
    }

    pub fn getNamedCaptureIndices(self: MatchResult, name: []const u8) ?CaptureIndices {
        for (self.named_groups) |ng| {
            if (std.mem.eql(u8, ng.name, name)) {
                if (self.getCaptureIndices(ng.index)) |value| return value;
            }
        }
        return null;
    }
};

pub const MatchIterator = struct {
    re: *const Regex,
    subject: Subject,
    scratch: *Scratch,
    out: *MatchSlots,
    limits: ExecLimits,
    index: usize = 0,
    done: bool = true,

    pub const Match = struct {
        start: usize,
        end: usize,
        slots: []const ?usize,
    };

    pub fn next(_: *MatchIterator) ExecError!?Match {
        return null;
    }
};

pub const CompiledMeta = struct {
    group_count: u32 = 0,
    named_groups: []const NamedGroup = &.{},
};

pub const Regex = struct {
    compiled: CompiledMeta = .{},
    pattern: []const u8 = "",
    sticky: bool = false,
    limits: ExecLimits = .{},

    const Self = @This();

    pub fn compile(_: Allocator, _: []const u8) RegexError!Self {
        return error.UnsupportedFeature;
    }

    pub fn compileWithOptions(_: Allocator, _: []const u8, _: CompileOptions) RegexError!Self {
        return error.UnsupportedFeature;
    }

    pub fn deinit(_: Self) void {}

    pub fn getPattern(self: Self) []const u8 {
        return self.pattern;
    }

    pub fn groupCount(self: Self) u32 {
        return self.compiled.group_count;
    }

    pub fn slotCount(self: Self) usize {
        return 2 * (@as(usize, self.compiled.group_count) + 1);
    }

    pub fn execAt(_: *const Self, _: Subject, _: usize, _: *Scratch, _: *MatchSlots, _: ExecLimits) ExecError!bool {
        return false;
    }

    pub fn advanceIndex(_: Self, subject: Subject, index: usize) usize {
        return subject.advanceIndex(.code_unit, index);
    }

    pub fn iterator(self: *const Self, subject: Subject, scratch: *Scratch, out: *MatchSlots, limits: ExecLimits) MatchIterator {
        return .{
            .re = self,
            .subject = subject,
            .scratch = scratch,
            .out = out,
            .limits = limits,
            .done = true,
        };
    }

    pub fn matchFull(_: Self, _: []const u8) RegexError!bool {
        return error.UnsupportedFeature;
    }

    pub fn test_(_: Self, _: []const u8) RegexError!bool {
        return error.UnsupportedFeature;
    }

    pub fn find(_: Self, _: []const u8) RegexError!?MatchResult {
        return error.UnsupportedFeature;
    }

    pub fn findAt(_: Self, _: []const u8, _: usize) RegexError!?MatchResult {
        return error.UnsupportedFeature;
    }

    pub fn findFrom(_: Self, _: []const u8, _: usize) RegexError!?MatchResult {
        return error.UnsupportedFeature;
    }

    pub fn findAll(_: Self, _: []const u8) RegexError!std.ArrayListUnmanaged(MatchResult) {
        return error.UnsupportedFeature;
    }
};

pub const unicode = struct {
    pub const UnicodeProperty = enum(u8) {
        L,
        Lu,
        Ll,
        Lt,
        Lm,
        Lo,
        M,
        Mn,
        Mc,
        Me,
        N,
        Nd,
        Nl,
        No,
        P,
        Pc,
        Pd,
        Ps,
        Pe,
        Pi,
        Pf,
        Po,
        S,
        Sm,
        Sc,
        Sk,
        So,
        Z,
        Zs,
        Zl,
        Zp,
        C,
        Cc,
        Cf,
        Co,
        Cs,
        ASCII_Hex_Digit,
        Bidi_Control,
        Dash,
        Deprecated,
        Diacritic,
        Extender,
        Hex_Digit,
        IDS_Binary_Operator,
        IDS_Trinary_Operator,
        Ideographic,
        Join_Control,
        Logical_Order_Exception,
        Noncharacter_Code_Point,
        Pattern_Syntax,
        Pattern_White_Space,
        Quotation_Mark,
        Radical,
        Regional_Indicator,
        Sentence_Terminal,
        Soft_Dotted,
        Terminal_Punctuation,
        Unified_Ideograph,
        Variation_Selector,
        White_Space,
        Alphabetic,
        Cased,
        Case_Ignorable,
        Changes_When_Casefolded,
        Changes_When_Casemapped,
        Changes_When_Lowercased,
        Changes_When_Titlecased,
        Changes_When_Uppercased,
        Default_Ignorable_Code_Point,
        Grapheme_Base,
        Grapheme_Extend,
        ID_Continue,
        ID_Start,
        Lowercase,
        Math,
        Uppercase,
        XID_Continue,
        XID_Start,
        Emoji,
        Emoji_Component,
        Emoji_Modifier,
        Emoji_Modifier_Base,
        Emoji_Presentation,
        Extended_Pictographic,
        Bidi_Mirrored,
        Assigned,
        ASCII,
        Any,
        LC,
        Changes_When_NFKC_Casefolded,
        Cn,
    };

    pub fn isInCategory(cp: u21, cat: UnicodeProperty) bool {
        return switch (cat) {
            .Zs => cp == 0x20 or cp == 0xA0 or cp == 0x1680 or
                (cp >= 0x2000 and cp <= 0x200A) or
                cp == 0x202F or cp == 0x205F or cp == 0x3000,
            .Lu => (cp >= 'A' and cp <= 'Z') or
                (cp >= 0xC0 and cp <= 0xD6) or
                (cp >= 0xD8 and cp <= 0xDE),
            .Ll => (cp >= 'a' and cp <= 'z') or
                (cp >= 0xDF and cp <= 0xF6) or
                (cp >= 0xF8 and cp <= 0xFF),
            .Nd => cp >= '0' and cp <= '9',
            .Pc => cp == '_',
            else => false,
        };
    }
};

pub fn test_(_: Allocator, _: []const u8, _: []const u8) RegexError!bool {
    return error.UnsupportedFeature;
}

pub fn find(_: Allocator, _: []const u8, _: []const u8) RegexError!?MatchResult {
    return error.UnsupportedFeature;
}

pub fn findAll(_: Allocator, _: []const u8, _: []const u8) RegexError!std.ArrayListUnmanaged(MatchResult) {
    return error.UnsupportedFeature;
}
