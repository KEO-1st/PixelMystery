// Quick static checks: fast, no Roblox Studio needed.
// Usage: node tools/quick-check.mjs
// Checks:
//  1. Every file in the deploy manifest exists.
//  2. Every src/**/*.luau file is listed in the deploy manifest.
//  3. The test runner files reference only test modes known to RunTest.
//  4. No obvious secrets are tracked by git.
import { readFileSync, existsSync, readdirSync, statSync } from "node:fs";
import { execSync } from "node:child_process";
import { join, relative } from "node:path";

const root = process.cwd();
let passed = 0;
const failures = [];
const check = (ok, message) => {
  if (ok) {
    passed++;
    console.log("ok   - " + message);
  } else {
    failures.push(message);
    console.log("FAIL - " + message);
  }
};

// ---- 1 & 2: deploy manifest coverage ----
const deploySource = readFileSync(join(root, "tools/deploy.mjs"), "utf8");
const manifestLocal = [...deploySource.matchAll(/local:\s*"([^"]+)"/g)].map((m) => m[1]);
check(manifestLocal.length > 0, "deploy manifest has entries (" + manifestLocal.length + ")");
for (const local of manifestLocal) {
  check(existsSync(join(root, local)), "manifest file exists: " + local);
}

const walk = (dir) =>
  readdirSync(dir).flatMap((name) => {
    const full = join(dir, name);
    return statSync(full).isDirectory() ? walk(full) : [relative(root, full).replace(/\\/g, "/")];
  });
const srcFiles = walk(join(root, "src")).filter((f) => f.endsWith(".luau"));
for (const file of srcFiles) {
  check(manifestLocal.includes(file), "src file is deployed: " + file);
}

// ---- 3: test mode names ----
const runTest = readFileSync(join(root, "src/tests/RunTest.server.luau"), "utf8");
const knownBlock = runTest.match(/KNOWN_MODES\s*=\s*\{([\s\S]*?)\}/);
const knownModes = knownBlock ? [...knownBlock[1].matchAll(/(PM_[A-Za-z]+)\s*=/g)].map((m) => m[1]) : [];
check(knownModes.length > 0, "RunTest lists known test modes (" + knownModes.join(", ") + ")");
const toolFiles = walk(join(root, "tools")).filter((f) => f.endsWith(".luau"));
for (const file of toolFiles) {
  const text = readFileSync(join(root, file), "utf8");
  for (const match of text.matchAll(/"test"\s*=\s*"(PM_[A-Za-z]+)"|test\s*=\s*"(PM_[A-Za-z]+)"/g)) {
    const mode = match[1] || match[2];
    check(knownModes.includes(mode), file + " uses a known test mode: " + mode);
  }
}

// ---- 4: secret scan of tracked files ----
const SECRET_RE = /(gho_[A-Za-z0-9]{20,}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----)/;
let tracked = [];
try {
  tracked = execSync("git ls-files", { cwd: root, encoding: "utf8" })
    .split(/\r?\n/)
    .filter((f) => f && !/\.(jpg|jpeg|png|rbxl|rbxlx)$/i.test(f));
} catch {
  // Not a git repo: skip the scan source list.
}
if (tracked.length > 0) {
  for (const file of tracked) {
    const full = join(root, file);
    if (!existsSync(full)) continue;
    const text = readFileSync(full, "utf8");
    if (SECRET_RE.test(text)) {
      check(false, "possible secret in tracked file: " + file);
    }
  }
  check(true, "secret scan found no keys in " + tracked.length + " tracked text files");
}

// ---- 5: git state (information only) ----
try {
  const dirty = execSync("git status --porcelain", { cwd: root, encoding: "utf8" }).trim();
  console.log(dirty ? "info - git working tree has uncommitted changes" : "info - git working tree is clean");
} catch {
  console.log("info - git status not available");
}

console.log(failures.length === 0 ? `PASS: ${passed} quick checks passed` : `FAIL: ${failures.length} of ${passed + failures.length} quick checks failed`);
process.exit(failures.length === 0 ? 0 : 1);
