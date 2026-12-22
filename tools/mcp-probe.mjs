// Minimal MCP stdio client to verify the Roblox Studio MCP connection.
// Usage: node tools/mcp-probe.mjs [toolName] [jsonArgs]
import { spawn } from "node:child_process";
import { createInterface } from "node:readline";

const LOCALAPPDATA = process.env.LOCALAPPDATA;
const bat = `${LOCALAPPDATA}\\Roblox\\mcp.bat`;

const child = spawn("cmd.exe", ["/c", bat], {
  stdio: ["pipe", "pipe", "pipe"],
  windowsHide: true,
});

let stderr = "";
child.stderr.on("data", (d) => (stderr += d.toString()));

const rl = createInterface({ input: child.stdout });
let nextId = 1;
const pending = new Map();

rl.on("line", (line) => {
  const text = line.trim();
  if (!text) return;
  let msg;
  try {
    msg = JSON.parse(text);
  } catch {
    // Non-JSON stdout line, ignore.
    return;
  }
  if (msg.id !== undefined && pending.has(msg.id)) {
    pending.get(msg.id)(msg);
    pending.delete(msg.id);
  }
});

function send(method, params) {
  const id = nextId++;
  return new Promise((resolve, reject) => {
    const timer = setTimeout(
      () => reject(new Error(`timeout waiting for ${method} (id ${id})`)),
      30000
    );
    pending.set(id, (msg) => {
      clearTimeout(timer);
      resolve(msg);
    });
    child.stdin.write(JSON.stringify({ jsonrpc: "2.0", id, method, params }) + "\n");
  });
}

function notify(method, params) {
  child.stdin.write(JSON.stringify({ jsonrpc: "2.0", method, params }) + "\n");
}

function summarize(label, result) {
  console.log(`\n=== ${label} ===`);
  console.log(JSON.stringify(result, null, 2).slice(0, 6000));
}

try {
  const init = await send("initialize", {
    protocolVersion: "2024-11-05",
    capabilities: {},
    clientInfo: { name: "mcp-probe", version: "1.0.0" },
  });
  summarize("initialize", init);
  notify("notifications/initialized", {});

  const list = await send("tools/list", {});
  const tools = list.result?.tools ?? [];
  console.log(`\n=== tools/list ===\ncount: ${tools.length}`);
  console.log(tools.map((t) => t.name).join(", "));

  const toolName = process.argv[2] || "list_roblox_studios";
  const toolArgs = process.argv[3] ? JSON.parse(process.argv[3]) : {};
  const call = await send("tools/call", { name: toolName, arguments: toolArgs });
  summarize(`tools/call ${toolName}`, call);
} catch (err) {
  console.error("PROBE ERROR:", err.message);
  if (stderr.trim()) console.error("stderr:\n" + stderr.slice(0, 3000));
  process.exitCode = 1;
} finally {
  try {
    child.stdin.end();
  } catch {}
  setTimeout(() => child.kill(), 500);
}
