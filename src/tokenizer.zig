const std = @import("std");

pub const Token = struct {
    tag: Tag,
    loc: Loc,

    pub const Loc = struct {
        start: usize,
        end: usize,
    };

    pub const Tag = enum {
        left_brace,
        right_brace,
        left_paren,
        right_paren,
        comma,
        dot,
        minus,
        plus,
        semicolon,
        slash,
        star,

        // one or two chars
        bang,
        bang_equal,
        equal,
        equal_equal,
        greater,
        greater_equal,
        less,
        less_equal,

        // keywords
        and_,
        class_,
        else_,
        false_,
        fun_,
        for_,
        if_,
        nil_,
        or_,
        print_,
        return_,
        super_,
        this_,
        true_,
        var_,
        while_,

        string,
        number,
        identifier,

        comment,
        invalid,
        eof,
    };

    pub const keywords = std.StaticStringMap(Tag).initComptime(.{
        .{ "and", .and_ },
        .{ "class", .class_ },
        .{ "else", .else_ },
        .{ "false", .false_ },
        .{ "for", .for_ },
        .{ "fun", .fun_ },
        .{ "if", .if_ },
        .{ "nil", .nil_ },
        .{ "or", .or_ },
        .{ "print", .print_ },
        .{ "return", .return_ },
        .{ "super", .super_ },
        .{ "this", .this_ },
        .{ "true", .var_ },
        .{ "while", .while_ },
    });

    pub fn getKeyword(bytes: []const u8) ?Tag {
        return keywords.get(bytes);
    }
};

const State = enum {
    start,

    identifier,
    string_literal,
    number_literal,

    bang,
    equal,
    greater,
    less,

    slash,

    comment,
    invalid,
};

pub const Tokenizer = struct {
    buffer: [:0]const u8,
    index: usize,

    pub fn init(buffer: [:0]const u8) Tokenizer {
        return .{
            .buffer = buffer,
            .index = 0,
        };
    }

    pub fn next(self: *Tokenizer) Token {
        var result: Token = .{
            .tag = undefined,
            .loc = .{
                .start = self.index,
                .end = undefined,
            },
        };
        state: switch (State.start) {
            .start => switch (self.buffer[self.index]) {
                0 => {
                    if (self.index == self.buffer.len) {
                        return .{
                            .tag = .eof,
                            .loc = .{
                                .start = self.index,
                                .end = self.index,
                            },
                        };
                    } else {
                        continue :state .invalid;
                    }
                },
                ' ',
                '\n',
                '\t',
                '\r',
                => {
                    self.index += 1;
                    result.loc.start = self.index;
                    continue :state .start;
                },
                '(' => {
                    result.tag = .left_paren;
                    self.index += 1;
                },
                ')' => {
                    result.tag = .right_paren;
                    self.index += 1;
                },
                '{' => {
                    result.tag = .left_brace;
                    self.index += 1;
                },
                '}' => {
                    result.tag = .right_brace;
                    self.index += 1;
                },
                ',' => {
                    result.tag = .comma;
                    self.index += 1;
                },
                '.' => {
                    result.tag = .dot;
                    self.index += 1;
                },
                ';' => {
                    result.tag = .semicolon;
                    self.index += 1;
                },
                '!' => {
                    continue :state .bang;
                },
                '=' => {
                    continue :state .equal;
                },
                '<' => {
                    continue :state .less;
                },
                '>' => {
                    continue :state .greater;
                },
                '/' => {
                    continue :state .slash;
                },
                '"' => {
                    result.tag = .string;
                    continue :state .string_literal;
                },
                '0'...'9' => {
                    result.tag = .number;
                    continue :state .number_literal;
                },
                'a'...'z', 'A'...'Z', '_' => {
                    result.tag = .identifier;
                    continue :state .identifier;
                },
                else => continue :state .invalid,
            },
            .bang => {
                self.index += 1;
                switch (self.buffer[self.index]) {
                    '=' => {
                        result.tag = .bang_equal;
                        self.index += 1;
                    },
                    else => result.tag = .bang,
                }
            },
            .equal => {
                self.index += 1;
                switch (self.buffer[self.index]) {
                    '=' => {
                        result.tag = .equal_equal;
                        self.index += 1;
                    },
                    else => result.tag = .equal,
                }
            },
            .less => {
                self.index += 1;
                switch (self.buffer[self.index]) {
                    '=' => {
                        result.tag = .less_equal;
                        self.index += 1;
                    },
                    else => result.tag = .less,
                }
            },
            .greater => {
                self.index += 1;
                switch (self.buffer[self.index]) {
                    '=' => {
                        result.tag = .greater_equal;
                        self.index += 1;
                    },
                    else => result.tag = .greater,
                }
            },
            .slash => {
                self.index += 1;
                switch (self.buffer[self.index]) {
                    '/' => {
                        result.tag = .comment;
                        continue :state .comment;
                    },
                    else => result.tag = .slash,
                }
            },
            .comment => {
                self.index += 1;
                switch (self.buffer[self.index]) {
                    0 => {
                        if (self.index != self.buffer.len) {
                            continue :state .invalid;
                        } else {
                            return .{
                                .tag = .eof,
                                .loc = .{
                                    .start = self.index,
                                    .end = self.index,
                                },
                            };
                        }
                    },
                    '\n' => {
                        self.index += 1;
                        result.loc.start = self.index;
                        continue :state .start;
                    },
                    else => continue :state .comment,
                }
            },
            .identifier => {
                self.index += 1;
                switch (self.buffer[self.index]) {
                    'a'...'z', 'A'...'Z', '_', '0'...'9' => continue :state .identifier,
                    else => {
                        const ident = self.buffer[result.loc.start..self.index];
                        if (Token.getKeyword(ident)) |tag| {
                            result.tag = tag;
                        }
                    },
                }
            },
            .number_literal => {
                self.index += 1;
                switch (self.buffer[self.index]) {
                    '0'...'9' => continue :state .number_literal,
                    else => {},
                }
            },
            .string_literal => {
                self.index += 1;
                switch (self.buffer[self.index]) {
                    0 => {
                        if (self.index != self.buffer.len) {
                            continue :state .invalid;
                        } else {
                            result.tag = .invalid;
                        }
                    },
                    '\n' => result.tag = .invalid,
                    '"' => self.index += 1,
                    else => continue :state .string_literal,
                }
            },
            .invalid => {
                self.index += 1;
                switch (self.buffer[self.index]) {
                    0 => if (self.index == self.buffer.len) {
                        result.tag = .invalid;
                    } else {
                        continue :state .invalid;
                    },
                    '\n' => result.tag = .invalid,
                    else => continue :state .invalid,
                }
            },
        }

        result.loc.end = self.index;
        return result;
    }
};

test "test tokenizer" {
    try testTokenize("(\"abcd\")", &.{
        .left_paren,
        .string,
        .right_paren,
    });
}

fn testTokenize(source: [:0]const u8, expected_token_tags: []const Token.Tag) !void {
    var tokenizer = Tokenizer.init(source);
    for (expected_token_tags) |expected_token_tag| {
        const token = tokenizer.next();
        try std.testing.expectEqual(expected_token_tag, token.tag);
    }
    // Last token should always be eof, even when the last token was invalid,
    // in which case the tokenizer is in an invalid state, which can only be
    // recovered by opinionated means outside the scope of this implementation.
    const last_token = tokenizer.next();
    try std.testing.expectEqual(Token.Tag.eof, last_token.tag);
    try std.testing.expectEqual(source.len, last_token.loc.start);
    try std.testing.expectEqual(source.len, last_token.loc.end);
}
