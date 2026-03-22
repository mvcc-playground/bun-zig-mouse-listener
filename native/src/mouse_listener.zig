const std = @import("std");
const win32 = @import("win32");

const foundation = win32.foundation;
const windows_and_messaging = win32.ui.windows_and_messaging;
const threading = win32.system.threading;

const QUEUE_CAPACITY: usize = 4096;
const DEFAULT_POLL_MS: u32 = 16;
const MAX_POLL_MS: u32 = 1000;

pub const MouseEvent = extern struct {
    x: i32,
    y: i32,
    timestamp_ms: u64,
    sequence: u64,
};

const EventQueue = struct {
    buffer: [QUEUE_CAPACITY]MouseEvent = undefined,
    head: usize = 0,
    len: usize = 0,
    next_sequence: u64 = 1,
    mutex: std.Thread.Mutex = .{},

    fn push(self: *EventQueue, x: i32, y: i32) void {
        self.mutex.lock();
        defer self.mutex.unlock();

        const event = MouseEvent{
            .x = x,
            .y = y,
            .timestamp_ms = @as(u64, @intCast(std.time.milliTimestamp())),
            .sequence = self.next_sequence,
        };

        self.next_sequence +%= 1;

        if (self.len < QUEUE_CAPACITY) {
            const idx = (self.head + self.len) % QUEUE_CAPACITY;
            self.buffer[idx] = event;
            self.len += 1;
            return;
        }

        self.buffer[self.head] = event;
        self.head = (self.head + 1) % QUEUE_CAPACITY;
    }

    fn popBatch(self: *EventQueue, out_events: [*]MouseEvent, max_events: u32) u32 {
        if (@intFromPtr(out_events) == 0 or max_events == 0) {
            return 0;
        }

        self.mutex.lock();
        defer self.mutex.unlock();

        const requested: usize = @as(usize, @intCast(max_events));
        const available = self.len;
        const take = @min(requested, available);

        var i: usize = 0;
        while (i < take) : (i += 1) {
            const idx = (self.head + i) % QUEUE_CAPACITY;
            out_events[i] = self.buffer[idx];
        }

        self.head = (self.head + take) % QUEUE_CAPACITY;
        self.len -= take;

        return @as(u32, @intCast(take));
    }

    fn clear(self: *EventQueue) void {
        self.mutex.lock();
        defer self.mutex.unlock();
        self.head = 0;
        self.len = 0;
    }
};

var queue = EventQueue{};
var worker_thread: ?std.Thread = null;
var poll_ms = std.atomic.Value(u32).init(DEFAULT_POLL_MS);
var running = std.atomic.Value(u8).init(0);

fn isRunning() bool {
    return running.load(.acquire) == 1;
}

fn loop() void {
    var last_x: i32 = -2147483648;
    var last_y: i32 = -2147483648;

    while (isRunning()) {
        var point: foundation.POINT = undefined;
        if (windows_and_messaging.GetCursorPos(&point) != 0) {
            if (point.x != last_x or point.y != last_y) {
                last_x = point.x;
                last_y = point.y;
                queue.push(point.x, point.y);
            }
        }

        threading.Sleep(poll_ms.load(.acquire));
    }
}

pub export fn start_mouse_listener(requested_poll_ms: u32) bool {
    if (running.cmpxchgWeak(0, 1, .acq_rel, .acquire) != null) {
        return false;
    }

    queue.clear();

    const effective_poll: u32 = blk: {
        if (requested_poll_ms == 0) break :blk DEFAULT_POLL_MS;
        if (requested_poll_ms > MAX_POLL_MS) break :blk MAX_POLL_MS;
        break :blk requested_poll_ms;
    };
    poll_ms.store(effective_poll, .release);

    worker_thread = std.Thread.spawn(.{}, loop, .{}) catch {
        _ = running.swap(0, .acq_rel);
        return false;
    };

    return true;
}

pub export fn stop_mouse_listener() void {
    if (running.swap(0, .acq_rel) == 0) {
        return;
    }

    if (worker_thread) |thread| {
        thread.join();
        worker_thread = null;
    }
}

pub export fn read_mouse_events(out_events: [*]MouseEvent, max_events: u32) u32 {
    return queue.popBatch(out_events, max_events);
}

pub export fn get_listener_status() u32 {
    return if (isRunning()) 1 else 0;
}
