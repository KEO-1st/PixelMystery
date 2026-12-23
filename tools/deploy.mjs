// Deploys the local src/ Luau files into the open Roblox Studio place.
// Usage:
//   node tools/deploy.mjs [filter]   (filter = substring of local path or Studio path)
import { readFileSync, existsSync } from "node:fs";
import { callTool, executeLuau, resolveStudioId, sleep } from "./mcp-client.mjs";

const MANIFEST = [
  { local: "src/shared/Config.luau", path: "game.ReplicatedStorage.PM_Shared.Config", className: "ModuleScript" },
  { local: "src/shared/Types.luau", path: "game.ReplicatedStorage.PM_Shared.Types", className: "ModuleScript" },
  { local: "src/shared/IslandLayout.luau", path: "game.ReplicatedStorage.PM_Shared.IslandLayout", className: "ModuleScript" },
  { local: "src/server/Remotes.luau", path: "game.ServerScriptService.PM_Server.Remotes", className: "ModuleScript" },
  { local: "src/server/CharacterService.luau", path: "game.ServerScriptService.PM_Server.CharacterService", className: "ModuleScript" },
  { local: "src/server/RoleService.luau", path: "game.ServerScriptService.PM_Server.RoleService", className: "ModuleScript" },
  { local: "src/server/WeaponService.luau", path: "game.ServerScriptService.PM_Server.WeaponService", className: "ModuleScript" },
  { local: "src/server/CombatService.luau", path: "game.ServerScriptService.PM_Server.CombatService", className: "ModuleScript" },
  { local: "src/server/RoundService.luau", path: "game.ServerScriptService.PM_Server.RoundService", className: "ModuleScript" },
  { local: "src/server/ServerMain.server.luau", path: "game.ServerScriptService.PM_Server.ServerMain", className: "Script" },
  { local: "src/client/ClientMain.client.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.ClientMain", className: "LocalScript" },
  { local: "src/client/CameraController.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.CameraController", className: "ModuleScript" },
  { local: "src/client/HudController.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.HudController", className: "ModuleScript" },
  { local: "src/client/RoleRoulette.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.RoleRoulette", className: "ModuleScript" },
  { local: "src/client/InputController.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.InputController", className: "ModuleScript" },
  { local: "src/client/EffectsController.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.EffectsController", className: "ModuleScript" },
  { local: "src/client/PixelArtData.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.PixelArtData", className: "ModuleScript" },
  { local: "src/client/PixelCharacterController.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.PixelCharacterController", className: "ModuleScript" },
  { local: "src/client/HotbarController.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.HotbarController", className: "ModuleScript" },
  { local: "src/client/PixelWorldAssets.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.PixelWorldAssets", className: "ModuleScript" },
  { local: "src/client/PixelWorldArt.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.PixelWorldArt", className: "ModuleScript" },
  { local: "src/client/PixelWorldController.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.PixelWorldController", className: "ModuleScript" },
  { local: "src/client/PixelIslandController.luau", path: "game.StarterPlayer.StarterPlayerScripts.PM_Client.PixelIslandController", className: "ModuleScript" },
  { local: "src/tests/RunTest.server.luau", path: "game.ServerScriptService.PM_Tests.RunTest", className: "Script" },
];

const filter = process.argv[2] || "";
const items = MANIFEST.filter((m) => !filter || m.local.includes(filter) || m.path.includes(filter));
if (items.length === 0) {
  console.error("No manifest entries match filter:", filter);
  process.exit(1);
}

const RESOLVER = `
local function resolve(path)
  local parts = string.split(path, ".")
  local cur = game
  for i = 2, #parts do
    local child = cur:FindFirstChild(parts[i])
    if not child and i == 2 then
      local ok, svc = pcall(function() return game:GetService(parts[i]) end)
      if ok then child = svc end
    end
    if not child then return nil end
    cur = child
  end
  return cur
end
`;

const luauList = (paths) => paths.map((p) => JSON.stringify(p)).join(", ");

const studioId = await resolveStudioId();
console.log("Studio ID:", studioId);

// 1. Remove existing versions of the scripts we deploy.
const removeCode =
  RESOLVER +
  `
local removed = {}
for _, path in ipairs({ ${luauList(items.map((i) => i.path))} }) do
  local inst = resolve(path)
  if inst then
    inst:Destroy()
    table.insert(removed, path)
  end
end
return "removed " .. #removed
`;
let res = await executeLuau(removeCode, "Edit", { studioId });
console.log("Cleanup:", res.text.trim());
if (res.isError) process.exit(2);

// 2. Create each script with multi_edit.
let failures = 0;
for (const item of items) {
  if (!existsSync(item.local)) {
    console.error(`MISSING local file: ${item.local}`);
    failures++;
    continue;
  }
  const source = readFileSync(item.local, "utf8").replace(/^\uFEFF/, "").replace(/\r\n/g, "\n");
  const out = await callTool("multi_edit", {
    studio_id: studioId,
    datamodel_type: "Edit",
    file_path: item.path,
    className: item.className,
    edits: [{ old_string: "", new_string: source }],
  });
  const ok = !out.isError;
  console.log(`${ok ? "OK  " : "FAIL"} ${item.path} (${source.length} chars)` + (ok ? "" : " -> " + out.text.slice(0, 400)));
  if (!ok) failures++;
  await sleep(120);
}

// 3. Verify that every script exists and has the expected length.
const verifyCode =
  RESOLVER +
  `
local lines = {}
local ok = true
for _, entry in ipairs({ ${items
    .map((i) => `{ path = ${JSON.stringify(i.path)}, len = ${readFileSync(i.local, "utf8").replace(/\r\n/g, "\n").replace(/^\uFEFF/, "").length} }`)
    .join(", ")} }) do
  local inst = resolve(entry.path)
  if not inst then
    ok = false
    table.insert(lines, "MISSING " .. entry.path)
  else
    local source = inst:IsA("LuaSourceContainer") and inst.Source or ""
    local good = #source == entry.len
    if not good then ok = false end
    table.insert(lines, (good and "OK " or "LEN MISMATCH ") .. entry.path .. " class=" .. inst.ClassName .. " len=" .. #source .. "/" .. entry.len)
  end
end
return table.concat(lines, "\\n") .. "\\nALL_OK=" .. tostring(ok)
`;
res = await executeLuau(verifyCode, "Edit", { studioId });
console.log(res.text.trim());
if (res.isError || /ALL_OK=false/.test(res.text)) failures++;
process.exit(failures > 0 ? 2 : 0);
