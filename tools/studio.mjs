// Roblox Studio MCP helper with reconnect retry.
// Usage:
//   node tools/studio.mjs <toolName> '<jsonArgs>'
//   node tools/studio.mjs --schema <toolName> [more names...]
//   node tools/studio.mjs --list
import { callTool, rawListTools, resolveStudioId } from "./mcp-client.mjs";

const args = process.argv.slice(2);
let exitCode = 0;

try {
  if (args[0] === "--list") {
    const tools = await rawListTools();
    for (const t of tools) {
      console.log(`${t.name}: ${(t.description || "").split("\n")[0].slice(0, 140)}`);
    }
  } else if (args[0] === "--schema") {
    const tools = await rawListTools();
    for (const name of args.slice(1)) {
      const t = tools.find((x) => x.name === name);
      console.log(`\n=== ${name} ===`);
      console.log(t ? JSON.stringify(t, null, 2) : "NOT FOUND");
    }
  } else if (args[0]) {
    const tool = args[0];
    const toolArgs = args[1] ? JSON.parse(args[1]) : {};
    if (tool !== "list_roblox_studios" && !toolArgs.studio_id) {
      toolArgs.studio_id = await resolveStudioId();
    }
    const res = await callTool(tool, toolArgs);
    process.stdout.write(res.text + (res.text.endsWith("\n") ? "" : "\n"));
    if (res.isError) exitCode = 2;
  } else {
    console.error("usage: studio.mjs <tool> [json] | --list | --schema <names...>");
    exitCode = 1;
  }
} catch (err) {
  console.error("ERROR:", err.message);
  exitCode = 1;
}
process.exit(exitCode);
