// Runs a local .luau file inside Roblox Studio via execute_luau.
// Usage: node tools/luau.mjs <file.luau> [Edit|Server|Client] [timeoutSec]
import { readFileSync } from "node:fs";
import { executeLuau } from "./mcp-client.mjs";

const [file, datamodel = "Edit", timeoutArg] = process.argv.slice(2);
if (!file) {
  console.error("usage: node tools/luau.mjs <file.luau> [Edit|Server|Client] [timeoutSec]");
  process.exit(1);
}
const code = readFileSync(file, "utf8").replace(/^\uFEFF/, "");
const timeoutSec = timeoutArg ? Number(timeoutArg) : 240;
const res = await executeLuau(code, datamodel, { timeoutSec });
process.stdout.write(res.text + (res.text.endsWith("\n") ? "" : "\n"));
process.exit(res.isError ? 2 : 0);
