import { dlopen, FFIType, ptr, suffix } from "bun:ffi";
import { join } from "node:path";

const EVENT_SIZE = 24;
const MAX_BATCH = 512;
const READ_INTERVAL_MS = 16;
const POLL_MS = 16;

const dllPath = join(process.cwd(), "native", "zig-out", "bin", `mouse_listener.${suffix}`);

const lib = dlopen(dllPath, {
  start_mouse_listener: {
    args: [FFIType.u32],
    returns: FFIType.bool,
  },
  stop_mouse_listener: {
    args: [],
    returns: FFIType.void,
  },
  read_mouse_events: {
    args: [FFIType.ptr, FFIType.u32],
    returns: FFIType.u32,
  },
  get_listener_status: {
    args: [],
    returns: FFIType.u32,
  },
});

const raw = new Uint8Array(EVENT_SIZE * MAX_BATCH);
const rawPtr = ptr(raw);
let isShuttingDown = false;

const startOk = lib.symbols.start_mouse_listener(POLL_MS);
if (!startOk) {
  throw new Error("Failed to start mouse listener (already running or worker thread error).");
}

console.log(
  JSON.stringify({
    level: "info",
    event: "listener_started",
    dllPath,
    status: lib.symbols.get_listener_status(),
    pollMs: POLL_MS,
    readIntervalMs: READ_INTERVAL_MS,
  }),
);

function readI32(view: DataView, offset: number): number {
  return view.getInt32(offset, true);
}

function readU64(view: DataView, offset: number): bigint {
  return view.getBigUint64(offset, true);
}

function flushEvents(): void {
  const count = lib.symbols.read_mouse_events(rawPtr, MAX_BATCH);
  if (count === 0) {
    return;
  }

  const view = new DataView(raw.buffer, raw.byteOffset, raw.byteLength);
  for (let i = 0; i < count; i += 1) {
    const base = i * EVENT_SIZE;
    const x = readI32(view, base);
    const y = readI32(view, base + 4);
    const timestampMs = readU64(view, base + 8);
    const sequence = readU64(view, base + 16);

    console.log(
      JSON.stringify({
        level: "info",
        event: "mouse_move",
        batchSize: count,
        x,
        y,
        timestampMs: timestampMs.toString(),
        sequence: sequence.toString(),
      }),
    );
  }
}

const timer = setInterval(flushEvents, READ_INTERVAL_MS);

function shutdown(signal: string): void {
  if (isShuttingDown) {
    return;
  }
  isShuttingDown = true;
  clearInterval(timer);
  lib.symbols.stop_mouse_listener();
  console.log(
    JSON.stringify({
      level: "info",
      event: "listener_stopped",
      signal,
      status: lib.symbols.get_listener_status(),
    }),
  );
  process.exit(0);
}

process.on("SIGINT", () => shutdown("SIGINT"));
process.on("SIGTERM", () => shutdown("SIGTERM"));
