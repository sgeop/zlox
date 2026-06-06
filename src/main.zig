const std = @import("std");
const Io = std.Io;

const clap = @import("clap");
const zlox = @import("zlox");

const Error = error{ IllegalArgs, NotImplemented };

pub fn main(init: std.process.Init) !void {
    // define command-line flags using zig-clap comptime string
    const params = comptime clap.parseParamsComptime(
        \\-h, --help          Display this help message and exit
        \\-r, --repl          Open a (r)ead-(e)val-(p)rint-(l)oop
        \\-f, --file <str>    File path to lox source code to execute 
    );

    var diag = clap.Diagnostic{};

    var res = clap.parse(clap.Help, &params, clap.parsers.default, init.minimal.args, .{
        .diagnostic = &diag,
        .allocator = init.gpa,
    }) catch |err| {
        try diag.reportToFile(init.io, .stderr(), err);
        return err;
    };

    defer res.deinit();

    const arena: std.mem.Allocator = init.arena.allocator();

    // In order to do I/O operations need an `Io` instance.
    const io = init.io;

    if (res.args.help != 0) {
        std.debug.print("--help\n", .{});
        return;
    }
    if (res.args.repl != 0) {
        std.debug.print("Starting repl...", .{});
        return try startRepl(io, arena);
    }
    const filename = if (res.args.file) |f| f else unreachable;
    // const filename = "data/main.lox";

    try execLoxFile(io, arena, filename);
}

fn startRepl(io: Io, arena: std.mem.Allocator) !void {
    _ = io;
    _ = arena;
    return Error.NotImplemented;
}

fn execLoxFile(io: Io, _: std.mem.Allocator, filename: []const u8) !void {
    var read_buf: [1024]u8 = undefined;
    const file = try Io.Dir.cwd().openFile(io, filename, .{});
    defer file.close(io);

    var reader: Io.File.Reader = file.reader(io, &read_buf);

    var line_no: usize = 0;
    while (try reader.interface.takeDelimiter('\n')) |line| {
        line_no += 1;
        std.debug.print("{d:<4}{s}\n", .{ line_no, line });
    }

    return;
}
