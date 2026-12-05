#!/usr/bin/env node
'use strict';

// Installs, opens or removes the Coincide Mac app. The app itself is the same signed,
// notarized build that is on GitHub Releases; this script only downloads and copies it.

const { execFileSync } = require('child_process');
const crypto = require('crypto');
const fs = require('fs');
const os = require('os');
const path = require('path');

const pkg = require('../package.json');
const APP = '/Applications/Coincide.app';
const BUNDLE_ID = 'com.apoorvdarshan.coincide';
const DMG_URL = `https://github.com/apoorvdarshan/coincide/releases/download/v${pkg.version}/Coincide-${pkg.version}.dmg`;

function installedVersion() {
  const info = path.join(APP, 'Contents', 'Info.plist');
  if (!fs.existsSync(info)) return null;
  try {
    const read = (key) => execFileSync('/usr/libexec/PlistBuddy', ['-c', `Print :${key}`, info], { encoding: 'utf8' }).trim();
    return read('CFBundleIdentifier') === BUNDLE_ID ? read('CFBundleShortVersionString') : null;
  } catch (_) {
    return null;
  }
}

function newer(a, b) {
  const x = a.split('.').map(Number);
  const y = b.split('.').map(Number);
  for (let i = 0; i < 3; i++) {
    if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) > (y[i] || 0);
  }
  return false;
}

async function install() {
  const current = installedVersion();
  if (current && !newer(pkg.version, current)) {
    console.log(`Coincide ${current} is already in Applications.`);
    return;
  }
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'coincide-'));
  const dmg = path.join(dir, 'Coincide.dmg');
  const mount = path.join(dir, 'mount');
  try {
    console.log(`Downloading Coincide ${pkg.version}…`);
    const response = await fetch(DMG_URL);
    if (!response.ok) throw new Error(`download failed with HTTP ${response.status}`);
    const data = Buffer.from(await response.arrayBuffer());
    const sha = crypto.createHash('sha256').update(data).digest('hex');
    if (sha !== pkg.coincide.sha256) throw new Error('the download does not match the expected checksum');
    fs.writeFileSync(dmg, data);
    fs.mkdirSync(mount);
    execFileSync('/usr/bin/hdiutil', ['attach', '-nobrowse', '-readonly', '-mountpoint', mount, dmg], { stdio: 'ignore' });
    try {
      try { execFileSync('/usr/bin/osascript', ['-e', 'tell application id "com.apoorvdarshan.coincide" to quit'], { stdio: 'ignore' }); } catch (_) { /* not running */ }
      execFileSync('/bin/rm', ['-rf', APP]);
      execFileSync('/usr/bin/ditto', [path.join(mount, 'Coincide.app'), APP]);
    } finally {
      execFileSync('/usr/bin/hdiutil', ['detach', mount], { stdio: 'ignore' });
    }
    console.log('Coincide is in Applications.');
    console.log('Next: open Mail, choose Mail > Settings > Extensions and select Coincide.');
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

function open() {
  if (!installedVersion()) {
    console.error('Coincide is not installed. Run: coincide-mail install');
    process.exit(1);
  }
  execFileSync('/usr/bin/open', [APP], { stdio: 'inherit' });
}

function uninstall() {
  if (!installedVersion()) {
    console.log('Coincide is not in Applications.');
    return;
  }
  try { execFileSync('/usr/bin/osascript', ['-e', 'tell application id "com.apoorvdarshan.coincide" to quit'], { stdio: 'ignore' }); } catch (_) { /* not running */ }
  execFileSync('/bin/rm', ['-rf', APP]);
  console.log('Coincide was removed from Applications. Your settings and history were left in place.');
}

async function main() {
  const command = (process.argv[2] || 'open').toLowerCase();
  if (process.platform !== 'darwin') {
    console.error('Coincide runs on macOS only.');
    process.exit(command === 'postinstall' ? 0 : 1);
  }
  switch (command) {
    case 'postinstall':
      // A failed download must not break `npm install`; the person can run install again.
      try { await install(); } catch (error) { console.error(`Coincide could not be installed: ${error.message}\nRun: coincide-mail install`); }
      break;
    case 'install':
    case 'update':
      await install();
      break;
    case 'open':
      open();
      break;
    case 'uninstall':
      uninstall();
      break;
    case 'version':
    case '--version':
      console.log(`coincide-mail ${pkg.version}, app ${installedVersion() || 'not installed'}`);
      break;
    default:
      console.log('Usage: coincide-mail [open | install | update | uninstall | version]');
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exit(1);
});
