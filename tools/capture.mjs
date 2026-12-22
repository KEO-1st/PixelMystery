// Captures the Studio viewport and saves it as a PNG under tools/captures/.
// Usage: node tools/capture.mjs <name> [Edit|Client]
import { mkdirSync, writeFileSync } from "node:fs";
import { rawTool, resolveStudioId, sleep } from "./mcp-client.mjs";

const [nameArg, datamodel = "Client"] = process.argv.slice(2);
const name = nameArg || "capture";
mkdirSync("tools/captures", { recursive: true });

let studioId = null;
for (let attempt = 0; attempt < 12 && !studioId; attempt++) {
  try {
    studioId = await resolveStudioId();
  } catch {
    await sleep(1500);
  }
}
if (!studioId) {
  console.error("No Studio instance found.");
  process.exit(1);
}

let res = null;
for (let attempt = 1; attempt <= 8; attempt++) {
  res = await rawTool(
    "screen_capture",
    {
      studio_id: studioId,
      datamodel_type: datamodel,
      capture_id: "Capture_" + Date.now(),
    },
    120000
  );
  const text = JSON.stringify(res);
  if (!/No Roblox Studio instances/i.test(text)) break;
  await sleep(1200);
}

const content = res?.result?.content ?? [];
let saved = false;
for (const item of content) {
  if (item.type === "image" && item.data) {
    const ext = item.mimeType === "image/jpeg" ? "jpg" : "png";
    const path = `tools/captures/${name}.${ext}`;
    writeFileSync(path, Buffer.from(item.data, "base64"));
    console.log(`saved ${path} (${Buffer.byteLength(item.data, "base64")} bytes)`);
    saved = true;
  } else if (item.type === "text") {
    console.log("text:", item.text.slice(0, 500));
  }
}
if (!saved) {
  console.log("No image returned. Raw:", JSON.stringify(res).slice(0, 800));
  process.exit(2);
}
process.exit(0);
