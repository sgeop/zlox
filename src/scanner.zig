const std = @import("std");
const Io = std.Io;

pub const Error = error{ UnexpectedCharacter, UnterminatedString };

pub const TokenType = enum {
    // Single-character tokens
    LeftBrace,
    RightBrace,
    LeftParen,
    RightParen,
    Comma,
    Dot,
    Minus,
    Plus,
    Semicolon,
    Slash,
    Star,

    // One or two character tokens
    Bang,
    BangEqual,
    Equal,
    EqualEqual,
    Greater,
    GreaterEqual,
    Less,
    LessEqual,

    // Literals
    Identifier,
    String,
    Number,

    // Keywords
    And,
    Class,
    Else,
    False,
    Fun,
    For,
    If,
    Nil,
    Or,
    Print,
    Return,
    Super,
    This,
    True,
    Var,
    While,

    Comment,

    Eof,

    const Self = @This();
};

pub const Token = struct {
    token_type: TokenType,
    lexeme: []const u8,
    literal: Literal,
    line: usize,

    pub const Literal = union(enum) {
        void,
        int: i64,
        float: f64,
        str: []const u8,
        bool: bool,

        pub fn print(self: Literal, writer: *Io.Writer) !void {
            try switch (self) {
                .str => |s| writer.print("{s}", .{s}),
                .int => |i| writer.print("{d}", .{i}),
                .float => |f| writer.print("{d:.2}", .{f}),
                .bool => |b| writer.print("{}", .{b}),
                .void => writer.print("void", .{}),
            };
        }
    };

    pub fn init(token_type: TokenType, lexeme: []const u8, literal: Token.Literal, line: usize) Token {
        return .{
            .token_type = token_type,
            .lexeme = lexeme,
            .literal = literal,
            .line = line,
        };
    }

    pub fn print(self: Token, writer: *Io.Writer) !void {
        try writer.print("{s}: ", .{@tagName(self.token_type)});
        try self.literal.print(writer);
    }
};

const ScanError = struct {
    err: Error,
    msg: []const u8,
    line: usize,
};

pub const Scanner = struct {
    gpa: std.mem.Allocator,
    source: []const u8,
    start: usize,
    cur: usize,
    line: usize,
    errors: std.ArrayList(*ScanError),

    const keywords = std.StaticStringMap(TokenType).initComptime(.{
        .{ "and", .And },
        .{ "class", .Class },
        .{ "else", .Else },
        .{ "false", .False },
        .{ "for", .For },
        .{ "fun", .Fun },
        .{ "if", .If },
        .{ "nil", .Nil },
        .{ "or", .Or },
        .{ "print", .Print },
        .{ "return", .Return },
        .{ "super", .Super },
        .{ "this", .This },
        .{ "true", .Var },
        .{ "while", .While },
    });

    pub fn init(gpa: std.mem.Allocator, source: []const u8) Scanner {
        return .{
            .gpa = gpa,
            .source = source,
            .start = 0,
            .cur = 0,
            .line = 1,
            .errors = .empty,
        };
    }

    fn isAtEnd(self: *const Scanner) bool {
        return self.cur >= self.source.len;
    }

    pub fn next(self: *Scanner) !Token {
        const token = self.scanToken() catch |err| {
            if (!self.isAtEnd()) {
                try self.newError(err, self.source[self.start .. self.cur - 1], self.line);
            } else {
                try self.newError(err, "", self.line);
            }
            return err;
        };

        return token;
    }

    fn scanToken(self: *Scanner) Error!Token {
        self.start = self.cur;
        const char = self.advance();

        self.skipWhitespace();
        if (self.isAtEnd()) return self.newToken(TokenType.Eof);

        switch (char) {
            '(' => return self.newToken(TokenType.LeftParen),
            ')' => return self.newToken(TokenType.RightParen),
            '{' => return self.newToken(TokenType.LeftBrace),
            '}' => return self.newToken(TokenType.RightBrace),
            ',' => return self.newToken(TokenType.Comma),
            '.' => return self.newToken(TokenType.Dot),
            ';' => return self.newToken(TokenType.Semicolon),
            '*' => return self.newToken(TokenType.Star),
            '!' => return if (self.match('=')) self.newToken(TokenType.BangEqual) else self.newToken(TokenType.Bang),
            '=' => return if (self.match('=')) self.newToken(TokenType.EqualEqual) else self.newToken(TokenType.Equal),
            '<' => return if (self.match('=')) self.newToken(TokenType.LessEqual) else self.newToken(TokenType.Less),
            '>' => return if (self.match('=')) self.newToken(TokenType.EqualEqual) else self.newToken(TokenType.Equal),
            '/' => return self.newToken(TokenType.Slash),
            '"' => return self.string(),
            else => return Error.UnexpectedCharacter,
        }
    }

    fn advance(self: *Scanner) u8 {
        const char = self.source[self.cur];
        self.cur += 1;
        return char;
    }

    fn match(self: *Scanner, expected: u8) bool {
        if (self.isAtEnd()) return false;
        if (self.source[self.cur] != expected) return false;
        self.cur += 1;
        return true;
    }

    fn peek(self: *Scanner) u8 {
        if (self.isAtEnd()) return 0;
        return self.source[self.cur];
    }

    fn peekNext(self: *Scanner) u8 {
        if (self.cur + 1 >= self.source.len) return 0;
        return self.source[self.cur + 1];
    }

    fn skipWhitespace(self: *Scanner) void {
        while (true) {
            switch (self.peek()) {
                ' ', '\r', '\t' => {
                    _ = self.advance();
                },
                '\n' => {
                    self.line += 1;
                    _ = self.advance();
                },
                '/' => {
                    if (self.peekNext() == '/') {
                        while (self.peek() != '\n' and !self.isAtEnd()) {
                            _ = self.advance();
                        }
                    } else {
                        return;
                    }
                },
                else => return,
            }
        }
    }

    fn takeUntilOrEnd(self: *Scanner, char: u8) bool {
        while (self.peek() != char and !self.isAtEnd()) {
            _ = self.advance();
        }

        return !self.isAtEnd();
    }

    fn string(self: *Scanner) Error!Token {
        while (self.peek() != '"' and !self.isAtEnd()) {
            if (self.peek() == '\n') {
                self.line += 1;
                return Error.UnterminatedString;
            }

            _ = self.advance();
        }

        if (self.isAtEnd()) {
            return Error.UnterminatedString;
        }

        _ = self.advance();

        const str = self.source[self.start + 1 .. self.cur - 1];
        return self.newTokenLit(.String, .{ .str = str });
    }

    fn newToken(self: *Scanner, token_type: TokenType) Token {
        const text = self.source[self.start..self.cur];
        self.start = self.cur;
        return Token.init(token_type, text, .void, self.line);
    }

    fn newTokenLit(self: *Scanner, token_type: TokenType, literal: Token.Literal) Token {
        const text = self.source[self.start..self.cur];
        self.start = self.cur;
        return Token.init(token_type, text, literal, self.line);
    }

    fn newError(self: *Scanner, err_type: Error, msg: []const u8, line: usize) !void {
        const err = try self.gpa.create(ScanError);
        err.* = ScanError{
            .err = err_type,
            .msg = msg,
            .line = line,
        };

        try self.errors.append(self.gpa, err);
    }

    // pub fn scanToken(this

};

const testing = std.testing;

fn compareTokenType(stdout: *Io.Writer, actual: Token, expected_type: TokenType) !void {
    try stdout.print("actual token is: ", .{});
    try actual.print(stdout);
    try stdout.print("\n\n", .{});
    try stdout.flush();

    try testing.expectEqual(actual.token_type, expected_type);
}

const ScannerTest = struct {
    // stdout: *Io.Writer,
    writer: Io.File.Writer,
    scanner: Scanner,

    fn init(gpa: std.mem.Allocator, buffer: *[1024]u8, source: []const u8) ScannerTest {
        return .{
            .writer = std.Io.File.stdout().writer(testing.io, buffer),
            .scanner = Scanner.init(gpa, source),
        };
    }

    fn stdout(self: *ScannerTest) *Io.Writer {
        // return self.file.writer(testing.io, &buffer).interface,
        return &self.writer.interface;
    }

    fn expectNext(self: *ScannerTest, expected_type: TokenType, expected_lit: ?Token.Literal) !void {
        defer _ = self.stdout().flush() catch unreachable;
        const actual = try self.scanner.scanToken();
        try self.stdout().print("actual token is: ", .{});
        try actual.print(self.stdout());
        try self.stdout().print("\n", .{});

        try testing.expectEqual(actual.token_type, expected_type);
        if (expected_lit) |lit| {
            switch (lit) {
                .str => try testing.expect(std.mem.eql(u8, lit.str, actual.literal.str)),
                else => try testing.expectEqual(lit, actual.literal),
            }
        }
    }
};

test "scanner test" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var buffer: [1024]u8 = undefined;
    const input = "(\"hello\")*";
    var scanner = ScannerTest.init(arena.allocator(), &buffer, input);

    try scanner.expectNext(TokenType.LeftParen, null);
    try scanner.expectNext(TokenType.String, Token.Literal{ .str = "hello" });
    try scanner.expectNext(TokenType.RightParen, null);

    // const token1 = try scanner.scanToken();
    // try compareTokenType(stdout, token1, TokenType.LeftParen);

    // const token2 = try scanner.scanToken();
    // try compareTokenType(stdout, token2, TokenType.String);
    // try testing.expect(std.mem.eql(u8, token2.literal.str, "hello"));

    // const token3 = try scanner.scanToken();
    // try compareTokenType(stdout, token3, TokenType.RightParen);

    // const token4 = try scanner.scanToken();
    // try compareTokenType(stdout, token4, TokenType.Star);

    // // add more tests
    // const token5 = try scanner.scanToken();
    // try compareTokenType(stdout, token5, TokenType.Eof);

    // try testing.expect(scanner.cur == 9);
}

test "scanner errors" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    const input = "==(\"yoyoyo";
    var scanner = Scanner.init(arena.allocator(), input);

    const tokens = [_]TokenType{ .EqualEqual, .LeftParen };

    for (tokens, 0..) |t, i| {
        if (i < 2) {
            const token = try scanner.next();
            try testing.expectEqual(token.token_type, t);
        } else {
            _ = scanner.next() catch |err| {
                std.debug.print("error count: {d}, err type: {}", .{ scanner.errors.items.len, err });
            };
        }
    }
}
