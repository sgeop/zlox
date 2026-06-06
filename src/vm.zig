const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;

const Chunk = struct {
    code: std.ArrayList(u8),
    constants: std.ArrayList(Value),

    pub const OpCode = enum(u8) {
        constant,
        @"return",
    };

    pub const empty = Chunk{
        .code = .empty,
        .constants = .empty,
    };

    pub fn append(self: *Chunk, gpa: Allocator, byte: u8) Allocator.Error!void {
        try self.code.append(gpa, byte);
    }

    const AddConstantError = Allocator.Error || error{TooManyConstants};

    pub fn addConstant(self: *Chunk, gpa: Allocator, value: Value) AddConstantError!u8 {
        if (self.constants.items.len > std.math.maxInt(u8)) {
            return error.TooManyConstants;
        }

        const new_index: u8 = @intCast(self.constants.items.len);
        try self.constants.append(gpa, value);

        return new_index;
    }

    pub fn deinit(self: *Chunk, gpa: Allocator) void {
        self.code.deinit(gpa);
        self.constants.deinit(gpa);
    }
};

pub const Value = f64;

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
