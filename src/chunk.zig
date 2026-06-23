const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const Writer = Io.Writer;

pub const Value = @import("value.zig").Value;

pub const OpCode = enum(u8) {
    nil,
    true_,
    false_,
    greater,
    less,
    add,
    subtract,
    multiply,
    divide,
    not,
    negate,
    return_,
    print,
    // const instructions
    constant,
    define_global,
    get_global,
    set_global,

    const Self = @This();

    pub fn repr(self: Self) []const u8 {
        return switch (self) {
            .nil => "OP_NIL",
            .constant => "OP_CONSTANT",
            .true_ => "OP_TRUE",
            .false_ => "OP_FALSE",
            .greater => "OP_GREATER",
            .less => "OP_LESS",
            .add => "OP_ADD",
            .subtract => "OP_SUBTRACT",
            .multiply => "OP_MULTIPLY",
            .divide => "OP_DIVIDE",
            .not => "OP_NOT",
            .negate => "OP_NEGATE",
            .return_ => "OP_RETURN",
            .print => "OP_PRINT",
            .get_global => "OP_GET_GLOBAL",
            .set_global => "OP_SET_GLOBAL",
            .define_global => "OP_DEFINE_GLOBAL",
        };
    }
};

const Chunk = struct {
    code: std.ArrayList(u8),
    constants: std.ArrayList(Value),

    const Self = @This();

    const Error = Allocator.Error || error{TooManyConstants};

    pub fn init() Self {
        return .{
            .code = .empty,
            .constants = .empty,
        };
    }

    pub fn append(self: *Self, gpa: Allocator, byte: u8) Allocator.Error!void {
        try self.code.append(gpa, byte);
    }

    pub fn addConstant(self: *Chunk, gpa: Allocator, value: Value) Error!u8 {
        if (self.constants.items.len > std.math.maxInt(u8)) {
            return error.TooManyConstants;
        }

        try self.constants.append(gpa, value);

        return @intCast(self.constants.len);
    }

    pub fn write(self: *Self, gpa: Allocator, byte: u8) Allocator.Error!void {
        try self.code.append(gpa, byte);
    }

    pub fn writeOp(self: *Chunk, gpa: Allocator, op: OpCode) Allocator.Error!void {
        try self.code.append(gpa, @intFromEnum(op));
    }

    pub fn deinit(self: *Chunk, gpa: Allocator) void {
        self.code.deinit(gpa);
        self.constants.deinit(gpa);
    }

    pub fn disassemble(self: *Self, name: []const u8, writer: *Writer) !void {
        try writer.print("== {s} ==\n", .{name});

        var offset: usize = 0;
        while (offset < self.code.items.len) {
            try writer.print("{:0>4} ", .{offset});
            offset = try self.disassembleCode(offset, writer);
        }
    }

    fn disassembleCode(self: *Self, offset: usize, writer: *Writer) !usize {
        const instr: OpCode = @enumFromInt(self.code.items[offset]);
        try writer.print("{s:<16}", .{instr.repr()});

        switch (instr) {
            .nil, .true_, .false_, .equal, .greater, .less, .not, .add, .subtract, .multiply, .divide, .negate, .print, .return_ => {
                return simpleInstruction(offset, writer);
            },
            .constant, .get_global, .set_global, .define_global => {
                return offset + 1;
            },
        }
    }

    fn simpleInstruction(offset: usize, writer: *Writer) !usize {
        try writer.print("\n", .{});
        return offset + 1;
    }

    fn constInstruction(self: *Self, offset: usize, writer: *Writer) !usize {
        const constant = self.code.items[offset + 1];
        try writer.print(" {} {f}\n", .{ constant, self.constants.items[constant] });
    }
};

pub fn disassembleChunk(chunk: *const Chunk, name: []const u8, writer: *Io.Writer) Io.Writer.Error!void {
    try writer.print("== {s} ==\n", .{name});

    var offset: usize = 0;

    while (offset < chunk.code.items.len) {
        offset = try disassembleInstruction(chunk, offset, writer);
    }
}

pub fn disassembleInstruction(chunk: *const Chunk, offset: usize, writer: *Io.Writer) Io.Writer.Error!usize {
    try writer.print("{d:04} ", .{offset});

    const instruction: Chunk.OpCode = @enumFromInt(chunk.code.items[offset]);

    switch (instruction) {
        .@"return" => {
            try writer.print("{s}\n", .{@tagName(instruction)});
            return offset + 1;
        },
        .constant => {
            const constant = chunk.code.items[offset + 1];
            const value = chunk.constants.items[constant];
            try writer.print("{s:<16} {d:04} '{d}'\n", .{ @tagName(instruction), constant, value });
            return offset + 2;
        },
    }
}

const testing = std.testing;

test "write opcode" {
    const gpa = std.testing.allocator;

    const stdout_file = std.Io.File.stdout();
    var buffer: [1024]u8 = undefined;
    var stdout_writer: std.Io.File.Writer = stdout_file.writer(testing.io, &buffer);
    const writer: *Io.Writer = &stdout_writer.interface;

    var chunk = Chunk.empty;

    defer chunk.deinit(gpa);

    const constant = try chunk.addConstant(gpa, 1.2);
    try chunk.append(gpa, @intFromEnum(Chunk.OpCode.constant));
    try chunk.append(gpa, constant);

    try chunk.append(gpa, @intFromEnum(Chunk.OpCode.@"return"));

    _ = try disassembleChunk(&chunk, "test chunk", writer);
    try writer.flush();
}
