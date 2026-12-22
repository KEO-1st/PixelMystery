// Minimal MCP stdio client for the official Roblox Studio MCP launcher (mcp.bat).
import { spawn } from "node:child_process";
import { createInterface } from "node:readline";

const BAT = `${process.env.LOCALAPPDATA}\\Roblox\\mcp.bat`;
export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Transient Studio MCP failures: connection drops or a call that timed out.
const TRANSIENT_RE = /No Roblox Studio instances|MCP process exited|timeout waiting|Connection failed|ECONNRESET|ECONNREFUSED/i;

// Polls a synchronous or async condition until it is truthy or the timeout ends.
// Prefer this over fixed sleeps when waiting for a game or Studio state.
export async function waitFor(condition, { timeoutMs = 60000, intervalMs = 250, label = "condition" } = {}) {
  const start = Date.now();
  for (;;) {
    let value = false;
    try {
      value = await condition();
    } catch {
      value = false;
    }
    if (value) return value;
    if (Date.now() - start >= timeoutMs) {
      throw new Error(`TIMEOUT waiting for: ${label} (${timeoutMs}ms)`);
    }
    await sleep(intervalMs);
  }
}

// Returns the DataModel name (Edit, Client or Server) that Studio reports as
// focused in the viewport. execute_luau only acts on the focused DataModel.
export async function getFocusedDataModel() {
  const res = await callTool("get_studio_state", {});
  const match = res.text.match(/Focused DataModel in the viewport:\s*([A-Za-z]+)/);
  return match ? match[1] : null;
}

// Polls until the wanted DataModel is focused (or the timeout ends).
export async function waitForFocus(datamodel, timeoutMs = 60000) {
  return waitFor(async () => (await getFocusedDataModel()) === datamodel, {
    timeoutMs,
    intervalMs: 300,
    label: `${datamodel} DataModel focused in Studio viewport`,
  });
}

function openSession() {
  const child = spawn("cmd.exe", ["/c", BAT], {
    stdio: ["pipe", "pipe", "pipe"],
    windowsHide: true,
  });
  let stderr = "";
  child.stderr.on("data", (d) => (stderr += d.toString()));
  const rl = createInterface({ input: child.stdout });
  let nextId = 1;
  const pending = new Map();
  let closed = false;

  rl.on("line", (line) => {
    const text = line.trim();
    if (!text) return;
    let msg;
    try {
      msg = JSON.parse(text);
    } catch {
      return;
    }
    if (msg.id !== undefined && pending.has(msg.id)) {
      pending.get(msg.id)(msg);
      pending.delete(msg.id);
    }
  });
  child.on("exit", () => {
    closed = true;
    for (const [, reject] of pending) reject(new Error("MCP process exited"));
    pending.clear();
  });

  const request = (method, params, timeoutMs = 300000) =>
    new Promise((resolve, reject) => {
      if (closed) return reject(new Error("MCP process closed"));
      const id = nextId++;
      const timer = setTimeout(() => {
        pending.delete(id);
        reject(new Error(`timeout waiting for ${method}`));
      }, timeoutMs);
      pending.set(id, (msg) => {
        clearTimeout(timer);
        resolve(msg);
      });
      child.stdin.write(JSON.stringify({ jsonrpc: "2.0", id, method, params }) + "\n");
    });
  const notify = (method, params) => {
    if (!closed) child.stdin.write(JSON.stringify({ jsonrpc: "2.0", method, params }) + "\n");
  };
  const close = () => {
    try {
      rl.close();
    } catch {}
    try {
      child.stdin.end();
    } catch {}
    setTimeout(() => {
      try {
        child.kill();
      } catch {}
    }, 120);
  };
  const init = async () => {
    await request(
      "initialize",
      {
        protocolVersion: "2024-11-05",
        capabilities: {},
        clientInfo: { name: "pm-studio-tools", version: "1.0.0" },
      },
      30000
    );
    notify("notifications/initialized", {});
  };
  return { request, close, init, getStderr: () => stderr };
}

export async function rawTool(tool, args = {}, timeoutMs = 300000) {
  const session = openSession();
  try {
    await session.init();
    return await session.request("tools/call", { name: tool, arguments: args }, timeoutMs);
  } finally {
    session.close();
  }
}

export async function rawListTools() {
  const session = openSession();
  try {
    await session.init();
    const res = await session.request("tools/list", {}, 30000);
    return res.result?.tools ?? [];
  } finally {
    session.close();
  }
}

function extractText(res) {
  const content = res?.result?.content ?? [];
  return content
    .filter((c) => c.type === "text")
    .map((c) => c.text)
    .join("\n");
}

// Calls a tool and retries when Studio reports that no instance is connected
// (the connection may drop between separate mcp.bat processes).
export async function callTool(tool, args = {}, opts = {}) {
  const attempts = opts.attempts ?? 10;
  const timeoutMs = (opts.timeoutSec ?? 240) * 1000 + 30000;
  let lastText = "";
  let lastError = null;
  for (let attempt = 1; attempt <= attempts; attempt++) {
    let res;
    try {
      res = await rawTool(tool, args, timeoutMs);
    } catch (err) {
      lastError = err;
      await sleep(800);
      continue;
    }
    if (res.error) {
      lastText = "RPC ERROR: " + JSON.stringify(res.error);
      if (TRANSIENT_RE.test(lastText)) {
        await sleep(600 + Math.floor(Math.random() * 600));
        continue;
      }
      return { text: lastText, isError: true };
    }
    const text = extractText(res);
    if (TRANSIENT_RE.test(text)) {
      lastText = text;
      await sleep(700 + Math.floor(Math.random() * 600));
      continue;
    }
    return { text, isError: !!res.result?.isError };
  }
  return {
    text: lastText || `Connection failed: ${lastError?.message}`,
    isError: true,
    disconnected: true,
  };
}

export async function resolveStudioId() {
  let lastText = "";
  for (let attempt = 1; attempt <= 12; attempt++) {
    const res = await callTool("list_roblox_studios", {});
    lastText = res.text;
    if (!res.isError) {
      try {
        const parsed = JSON.parse(res.text.trim());
        const studios = parsed.studios ?? [];
        if (studios.length > 0) return studios[0].id;
      } catch {}
    }
    await sleep(1500);
  }
  throw new Error("No Studio instance found. Last response: " + lastText.slice(0, 200));
}

// Runs Luau in the wanted DataModel. In Play mode execute_luau only acts on the
// focused DataModel, so wait for the focus first and retry when the focus moved.
export async function executeLuau(code, datamodel = "Edit", { studioId, timeoutSec = 240, waitFocus = true } = {}) {
  const sid = studioId ?? (await resolveStudioId());
  if (waitFocus && datamodel !== "Edit") {
    try {
      await waitForFocus(datamodel, 30000);
    } catch {
      // Fall through: the call below reports the real state.
    }
  }
  for (let attempt = 1; attempt <= 3; attempt++) {
    const res = await callTool(
      "execute_luau",
      { studio_id: sid, code, datamodel_type: datamodel, timeout: timeoutSec },
      { timeoutSec }
    );
    if (datamodel === "Edit" || !/DataModel|not focused|not available/i.test(res.text)) {
      return res;
    }
    await sleep(400);
  }
  return callTool(
    "execute_luau",
    { studio_id: sid, code, datamodel_type: datamodel, timeout: timeoutSec },
    { timeoutSec }
  );
}
