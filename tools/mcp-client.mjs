// Minimal MCP stdio client for the official Roblox Studio MCP launcher (mcp.bat).
import { spawn } from "node:child_process";
import { createInterface } from "node:readline";

const BAT = `${process.env.LOCALAPPDATA}\\Roblox\\mcp.bat`;
export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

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
      if (/No Roblox Studio instances/i.test(lastText)) {
        await sleep(800);
        continue;
      }
      return { text: lastText, isError: true };
    }
    const text = extractText(res);
    if (/No Roblox Studio instances are connected/i.test(text)) {
      lastText = text;
      await sleep(900);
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

export async function executeLuau(code, datamodel = "Edit", { studioId, timeoutSec = 240 } = {}) {
  const sid = studioId ?? (await resolveStudioId());
  return callTool(
    "execute_luau",
    { studio_id: sid, code, datamodel_type: datamodel, timeout: timeoutSec },
    { timeoutSec }
  );
}
