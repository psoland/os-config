import assert from "node:assert/strict";
import { EventEmitter } from "node:events";
import test from "node:test";

import {
  createLazygitExtension,
  resolveRexBinary,
} from "../../config/hunk/extensions/lazygit.ts";

function makeFakeChild() {
  const child = new EventEmitter();
  child.stdout = new EventEmitter();
  child.stderr = new EventEmitter();
  child.killed = false;
  child.kill = () => {
    child.killed = true;
    return true;
  };
  return child;
}

function mountExtension(deps) {
  let commandHandler = null;
  const shutdownHandlers = [];
  const hunk = {
    registerCommand(_spec, handler) {
      commandHandler = handler;
    },
    on(event, handler) {
      if (event === "shutdown") shutdownHandlers.push(handler);
    },
  };
  createLazygitExtension(deps)(hunk);
  assert.ok(commandHandler, "expected lazygit extension to register a command");
  return {
    run: (ctx) => commandHandler(ctx),
    shutdown: () => shutdownHandlers.forEach((fn) => fn()),
  };
}

function makeCtx(cwd = "/repo/project") {
  const notices = [];
  const executed = [];
  return {
    cwd,
    notify(message, type) {
      notices.push({ message, type });
    },
    commands: {
      execute(id) {
        executed.push(id);
        return true;
      },
    },
    notices,
    executed,
  };
}

test("resolveRexBinary prefers REX_BIN_DIR, then PATH, then macOS app bundle", () => {
  assert.equal(
    resolveRexBinary(
      { REX_BIN_DIR: "/nix/store/rex/bin", PATH: "/usr/bin" },
      "linux",
      "/home/u",
      (p) => p === "/nix/store/rex/bin/rex",
    ),
    "/nix/store/rex/bin/rex",
  );

  assert.equal(
    resolveRexBinary(
      { PATH: "/usr/bin:/custom/bin" },
      "linux",
      "/home/u",
      (p) => p === "/custom/bin/rex",
    ),
    "/custom/bin/rex",
  );

  const macPath =
    "/Users/u/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex";
  assert.equal(
    resolveRexBinary({ PATH: "/usr/bin" }, "darwin", "/Users/u", (p) => p === macPath),
    macPath,
  );
});

test("warns and spawns nothing when Hunk is not running inside Rex", async () => {
  let spawnCount = 0;
  const ext = mountExtension({
    env: {},
    spawnProcess: () => {
      spawnCount += 1;
      return makeFakeChild();
    },
  });
  const ctx = makeCtx();
  await ext.run(ctx);

  assert.equal(spawnCount, 0);
  assert.equal(ctx.notices.length, 1);
  assert.equal(ctx.notices[0].type, "warning");
});

test("opens Rex lazygit popup, waits for exit, deduplicates waiters, and refreshes Hunk", async () => {
  const calls = [];
  const waitChildren = [];
  const ext = mountExtension({
    env: {
      REX_SESSION: "session:1",
      REX_BLOCK: "block:hunk",
      REX_BIN_DIR: "/rex/bin",
    },
    exists: (p) => p === "/rex/bin/rex",
    spawnProcess: (cmd, args) => {
      calls.push({ cmd, args });
      const child = makeFakeChild();
      if (args[0] === "do") {
        queueMicrotask(() => {
          child.stdout.emit("data", JSON.stringify({ layer_id: "layer:1", block_id: "block:lg" }));
          child.emit("close", 0);
        });
      } else if (args[0] === "wait") {
        waitChildren.push(child);
      }
      return child;
    },
  });

  const ctx = makeCtx("/repo/with space=dir");
  await ext.run(ctx);

  assert.equal(calls.length, 2);
  assert.deepEqual(calls[0], {
    cmd: "/rex/bin/rex",
    args: [
      "do",
      "-s",
      "session:1",
      "-b",
      "block:hunk",
      "lazygit_open",
      "--args",
      JSON.stringify({ cwd: "/repo/with space=dir" }),
      "--json",
    ],
  });
  assert.deepEqual(calls[1], {
    cmd: "/rex/bin/rex",
    args: ["wait", "-s", "session:1", "block:lg"],
  });
  assert.deepEqual(ctx.executed, []);

  // Re-triggering while the same block_id is still alive focuses via rex do without duplicating rex wait.
  await ext.run(ctx);
  assert.equal(calls.length, 3);
  assert.equal(waitChildren.length, 1);

  // When lazygit exits, rex wait closes and triggers Hunk refresh.
  waitChildren[0].emit("close", 0);
  assert.deepEqual(ctx.executed, ["hunk.app.refresh"]);
});

test("reports a warning when rex do fails", async () => {
  const ext = mountExtension({
    env: { REX_SESSION: "session:1", REX_BLOCK: "block:hunk" },
    exists: () => false,
    spawnProcess: () => {
      const child = makeFakeChild();
      queueMicrotask(() => {
        child.stderr.emit("data", "unknown action: lazygit_open\n");
        child.emit("close", 1);
      });
      return child;
    },
  });

  const ctx = makeCtx();
  await ext.run(ctx);

  assert.equal(ctx.notices.length, 1);
  assert.match(ctx.notices[0].message, /unknown action: lazygit_open/);
  assert.deepEqual(ctx.executed, []);
});

test("kills active rex wait process on shutdown without refreshing", async () => {
  let waitChild = null;
  const ext = mountExtension({
    env: { REX_SESSION: "session:1", REX_BLOCK: "block:hunk" },
    exists: () => false,
    spawnProcess: (_cmd, args) => {
      const child = makeFakeChild();
      if (args[0] === "do") {
        queueMicrotask(() => {
          child.stdout.emit("data", JSON.stringify({ block_id: "block:lg" }));
          child.emit("close", 0);
        });
      } else {
        waitChild = child;
      }
      return child;
    },
  });

  const ctx = makeCtx();
  await ext.run(ctx);
  assert.ok(waitChild);

  ext.shutdown();
  assert.equal(waitChild.killed, true);
  waitChild.emit("close", null);
  assert.deepEqual(ctx.executed, []);
});
