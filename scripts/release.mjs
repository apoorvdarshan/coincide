import assert from "node:assert/strict";
import { copyFileSync, cpSync, mkdirSync, readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { join } from "node:path";
import { json, nodeTests, release, run, save, sha, text, unpack } from "../../homebrew-tap/scripts/mac-release.mjs";

process.chdir(fileURLToPath(new URL("../", import.meta.url)));
const manifest = "npm/package.json";
const feeds = ["website/latest.json", "website/public/latest.json"];
const installer = "bin/coincide-mail.js";
const dmg = version => `Coincide-${version}.dmg`;

await release({
  name: "coincide", title: "Coincide", pkg: "coincide-mail", branch: "main", output: "dist",
  generated: [manifest, ...feeds],
  assets: version => [dmg(version), "Coincide.dmg"],

  validate(version) {
    const config = readFileSync("Config/Shared.xcconfig", "utf8");
    assert.equal(config.match(/^MARKETING_VERSION = (.+)$/m)?.[1], version);
    assert.equal(json(manifest).version, version);
    assert.equal(json(manifest).name, "coincide-mail");
  },

  test() {
    const result = text("swift", "test", "--package-path", "Packages/CoincideCore");
    assert.match(result, /Test run with [1-9]\d* tests? .*passed/);
    console.log(result.split("\n").at(-1));
    nodeTests("scripts/scan-mail.test.js");
    run("node", "--check", `npm/${installer}`);
  },

  build({ dir, version, url, dry }) {
    run("env", `NOTARIZE=${dry ? 0 : 1}`, "scripts/build-dmg.sh", dir);
    const file = join(dir, dmg(version));
    copyFileSync(file, join(dir, "Coincide.dmg"));
    const sha256 = sha(readFileSync(file));
    const pkg = json(manifest);
    pkg.coincide.sha256 = sha256;
    const stage = join(dir, "npm");
    mkdirSync(stage);
    cpSync("npm/bin", join(stage, "bin"), { recursive: true });
    copyFileSync("npm/README.md", join(stage, "README.md"));
    save(join(stage, "package.json"), pkg);
    run("npm", "pack", stage, "--ignore-scripts", "--pack-destination", dir, "--silent");
    if (!dry) {
      save(manifest, pkg);
      for (const feed of feeds) save(feed, { version, url, sha256 });
    }
  },

  checkPackage(file, version, digest) {
    const pkg = JSON.parse(unpack(file, "package.json"));
    assert.equal(pkg.name, "coincide-mail");
    assert.equal(pkg.version, version);
    assert.equal(pkg.coincide.sha256, digest);
    assert.equal(pkg.bin["coincide-mail"], installer);
    assert.equal(pkg.scripts.postinstall, `node ${installer} postinstall`);
    assert(sha(unpack(file, installer)) === sha(readFileSync(`npm/${installer}`)), "Installer mismatch");
  },
});
