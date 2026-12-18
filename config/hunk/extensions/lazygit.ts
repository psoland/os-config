import { spawn, type ChildProcess } from "node:child_process";
import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { delimiter, join } from "node:path";
import type { HunkExtensionAPI } from "hunkdiff/extension";

const MAC_APP_REX_REL =
  "Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex";

export interface LazygitExtensionDeps {
  env?: NodeJS.ProcessEnv;
  platform?: NodeJS.Platform;
  home?: string;
  exists?: (path: string) => boolean;
  spawnProcess?: typeof spawn;
}

export function resolveRexBinary(
  env: NodeJS.ProcessEnv = process.env,
  platform: NodeJS.Platform = process.platform,
  home: string = homedir(),
  exists: (path: string) => boolean = existsSync,
): string {
  const rexBinDir = env.REX_BIN_DIR?.trim();
  if (rexBinDir) {
    const candidate = join(rexBinDir, "rex");
    if (exists(candidate)) {
      return candidate;
    }
  }

  const pathEntries = (env.PATH ?? "").split(delimiter).filter(Boolean);
  for (const dir of pathEntries) {
    const candidate = join(dir, "rex");
    if (exists(candidate)) {
      return candidate;
    }
  }

  if (platform === "darwin") {
    const macAppRex = join(home, MAC_APP_REX_REL);
    if (exists(macAppRex)) {
      return macAppRex;
    }
  }

  return "rex";
}

function runCommand(
  spawnProcess: typeof spawn,
  cmd: string,
  args: string[],
  env: NodeJS.ProcessEnv,
): Promise<{ code: number | null; stdout: string; stderr: string; error?: Error }> {
  return new Promise((resolve) => {
    let stdout = "";
    let stderr = "";
    let settled = false;
    const finish = (result: {
      code: number | null;
      stdout: string;
      stderr: string;
      error?: Error;
    }) => {
      if (settled) return;
      settled = true;
      resolve(result);
    };

    let child: ChildProcess;
    try {
      child = spawnProcess(cmd, args, {
        env,
        stdio: ["ignore", "pipe", "pipe"],
      });
    } catch (err) {
      finish({
        code: null,
        stdout,
        stderr,
        error: err instanceof Error ? err : new Error(String(err)),
      });
      return;
    }

    child.stdout?.on("data", (chunk: Buffer | string) => {
      stdout += chunk.toString();
    });
    child.stderr?.on("data", (chunk: Buffer | string) => {
      stderr += chunk.toString();
    });
    child.on("error", (error) => {
      finish({ code: null, stdout, stderr, error });
    });
    child.on("close", (code) => {
      finish({ code, stdout, stderr });
    });
  });
}

function firstLine(text: string): string {
  return (
    text
      .split(/\r?\n/)
      .map((line) => line.trim())
      .find(Boolean) ?? ""
  );
}

export function createLazygitExtension(deps: LazygitExtensionDeps = {}) {
  return function lazygitExtension(hunk: HunkExtensionAPI) {
    const env = deps.env ?? process.env;
    const platform = deps.platform ?? process.platform;
    const home = deps.home ?? homedir();
    const exists = deps.exists ?? existsSync;
    const spawnProcess = deps.spawnProcess ?? spawn;

    let launching = false;
    let shuttingDown = false;
    let waitingBlockId: string | null = null;
    let waitChild: ChildProcess | null = null;

    const stopWaiter = () => {
      waitingBlockId = null;
      if (waitChild) {
        try {
          waitChild.kill();
        } catch {
          // Process already exited.
        }
        waitChild = null;
      }
    };

    hunk.on("shutdown", () => {
      shuttingDown = true;
      stopWaiter();
    });

    hunk.registerCommand(
      { id: "open", title: "Open Lazygit", key: "ctrl+g" },
      async (ctx) => {
        const sessionId = env.REX_SESSION?.trim();
        const blockId = env.REX_BLOCK?.trim();
        if (!sessionId && !blockId) {
          ctx.notify("Lazygit popup requires running Hunk inside Rex", "warning");
          return;
        }

        if (launching) {
          return;
        }
        launching = true;

        let launchedBlockId: string | null = null;
        const rexBin = resolveRexBinary(env, platform, home, exists);
        try {
          const doArgs = ["do"];
          if (sessionId) doArgs.push("-s", sessionId);
          if (blockId) doArgs.push("-b", blockId);
          doArgs.push("lazygit_open", "--args", JSON.stringify({ cwd: ctx.cwd }), "--json");

          const result = await runCommand(spawnProcess, rexBin, doArgs, env);
          if (result.error) {
            ctx.notify(`Failed to launch Rex (${rexBin}): ${result.error.message}`, "warning");
            return;
          }
          if (result.code !== 0) {
            const detail = firstLine(result.stderr) || `rex exited with status ${result.code}`;
            ctx.notify(`Failed to open Lazygit: ${detail}`, "warning");
            return;
          }

          try {
            const parsed = JSON.parse(result.stdout) as { block_id?: unknown };
            if (typeof parsed?.block_id === "string" && parsed.block_id.length > 0) {
              launchedBlockId = parsed.block_id;
            }
          } catch {
            // Popup still opened even if stdout was not JSON; skip wait.
          }
        } finally {
          launching = false;
        }

        if (shuttingDown || !launchedBlockId || waitingBlockId === launchedBlockId) {
          return;
        }

        stopWaiter();
        const waitArgs = ["wait"];
        if (sessionId) waitArgs.push("-s", sessionId);
        waitArgs.push(launchedBlockId);

        let child: ChildProcess;
        try {
          child = spawnProcess(rexBin, waitArgs, {
            env,
            stdio: "ignore",
          });
        } catch {
          return;
        }

        waitingBlockId = launchedBlockId;
        waitChild = child;

        const clearIfCurrent = () => {
          if (waitChild === child) {
            waitChild = null;
            waitingBlockId = null;
          }
        };

        child.on("error", () => {
          clearIfCurrent();
        });

        child.on("close", () => {
          const wasCurrent = waitChild === child;
          clearIfCurrent();
          if (!wasCurrent || shuttingDown) {
            return;
          }
          try {
            ctx.commands.execute("hunk.app.refresh");
          } catch {
            // Ignore if Hunk session is already tearing down.
          }
        });
      },
    );
  };
}

export default createLazygitExtension();
