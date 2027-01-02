// Runs the in-game probes of tests/probes without anybody at the keyboard and prints their results.
//
//   node tools/probe.mjs single        a new single-player world
//   node tools/probe.mjs server        a dedicated server with one client: probes, rejoin, restart, crash, new character
//   node tools/probe.mjs lifestyle     the state probe on a server against the real server code of Lifestyle: Hobbies
//   node tools/probe.mjs single core   only what the mod itself does: blood, pain, state; "server core" as well
//   node tools/probe.mjs single p3     only these probes (p1 p5 cold p3 p4 blood health room panel loot p2 sounds); p3,p4
//                                      for several; loot loads the world once more; sounds run only when asked for
//   node tools/probe.mjs single p3 27  with this DayLength of the sandbox settings (4 is the usual 90 minutes)
//   node tools/probe.mjs single panel 4 RU   in this language of the game
//
// Needs Node 22.5+ and the installed game. Everything the game writes goes to .build/probe, the server listens on
// 127.0.0.1 only. Your own saves, mods and settings are not touched. A small game window appears and closes by itself.

import { execFileSync, spawn } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';

const ROOT = path.resolve(import.meta.dirname, '..');
const [mode, only = '', dayLength = '4', language = 'EN'] = process.argv.slice(2);
if (!['single', 'server', 'lifestyle'].includes(mode)) {
  console.log('Opens game windows. Say which run: node tools/probe.mjs single|server|lifestyle [core|probes] [DayLength] [EN|RU]');
  process.exit(1);
}
const PORT = 27401;
// Medical watches are that many times as frequent as usual, for the probe of the loot. The setting goes from 0 to 1.
const WATCHES = 0.25;
const USER = 'probe';
const PASSWORD = randomUUID();
const MODS = ['ExtensiveHealthReworkV2', 'IndoorClimateV2', 'EhrProbe'];
if (mode === 'lifestyle') MODS.push('LifestyleHobbies');
// Only for the probe that listens. The volume is zero then as well, see prepareClient.
const hasSound = only.split(',').includes('sounds');
const game = gameFolder();
const results = [];
const children = new Set();

function gameFolder() {
  if (process.env.PZ_HOME) return process.env.PZ_HOME;
  const answer = execFileSync('reg', ['query', 'HKCU\\Software\\Valve\\Steam', '/v', 'SteamPath'], { encoding: 'utf8' });
  const steam = answer.match(/REG_SZ\s+(.+)/)[1].trim();
  const libraries = fs.readFileSync(path.join(steam, 'steamapps/libraryfolders.vdf'), 'utf8');
  for (const [, library] of libraries.matchAll(/"path"\s+"([^"]+)"/g)) {
    const folder = path.join(library.replaceAll('\\\\', '\\'), 'steamapps/common/ProjectZomboid');
    if (fs.existsSync(path.join(folder, 'projectzomboid.jar'))) return folder;
  }
  throw new Error('Project Zomboid not found, set PZ_HOME');
}

const write = (file, text) => {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, text);
};
const report = (status, name, text) => {
  results.push({ status, name, text });
  console.log(`${status.padEnd(4)} ${name}: ${text}`);
};

function prepare(data) {
  fs.rmSync(data, { recursive: true, force: true });
  for (const source of ['Contents/mods', 'tests/probes']) {
    fs.cpSync(path.join(ROOT, source), path.join(data, 'mods'), { recursive: true });
  }
  if (mode === 'lifestyle') addLifestyle(data);
}

// Lifestyle is over 2 GB. Its handler of client commands needs only these files, copied from the subscribed mod.
function addLifestyle(data) {
  const source = path.join(game, '../../workshop/content/108600/3403870858/mods/Lifestyle/common/media');
  const target = path.join(data, 'mods/Lifestyle/42');
  for (const file of ['sandbox-options.txt', 'lua/shared/LSUtil.lua', 'lua/shared/LSSync.lua',
    'lua/shared/LSSOSharedTraits.lua', 'lua/server/LSCommandGuard.lua', 'lua/server/LSgetSO.lua',
    'lua/server/LSservercommands.lua']) {
    fs.cpSync(path.join(source, file), path.join(target, 'media', file));
  }
  write(path.join(target, 'mod.info'), 'name=Lifestyle, server code only\nid=LifestyleHobbies\n');
  fs.mkdirSync(path.join(data, 'mods/Lifestyle/common'));
}

const configure = (data, values) => write(path.join(data, 'mod_storage/ehrprobe/run.txt'),
  Object.entries(values).map(([key, value]) => `${key}=${value}\n`).join(''));

function prepareClient(data) {
  prepare(data);
  // The terms of service were accepted in the game itself; only that answer is carried over.
  const own = fs.readFileSync(path.join(os.homedir(), 'Zomboid/options.ini'), 'utf8');
  const terms = own.match(/^termsOfServiceVersion=.*$/m);
  if (!terms) throw new Error('Start the game once and accept its terms of service first');
  const options = { version: 8, width: 1024, height: 768, fullScreen: false, borderless: false, vsync: false,
    frameRate: 60, uncappedFPS: false, focusloss: false, soundVolume: 0, musicVolume: 0, ambientVolume: 0,
    jumpScareVolume: 0, vehicleEngineVolume: 0, voiceEnable: false, language, tutorialDone: true,
    showWelcomeMessage2: false, showSurvivalGuide: false, showFirstTimeSneakTutorial: false,
    showFirstTimeSearchTutorial: false, showFirstAnimalZoneInfo: false, timedActionGameSpeedReset: false };
  write(path.join(data, 'options.ini'),
    Object.entries(options).map(([key, value]) => `${key}=${value}`).concat(terms[0], '').join('\n'));
  write(path.join(data, 'mods/default.txt'),
    `VERSION = 1,\n\nmods\n{\n${MODS.map((id) => `    mod = ${id},\n`).join('')}}\n\nmaps\n{\n}\n`);
  write(path.join(data, 'mods/reset-mods-42_00.txt'), 'kept by tools/probe.mjs\n');
}

function prepareServer(data) {
  prepare(data);
  const ini = { DefaultPort: PORT, UDPPort: PORT + 1, UPnP: false, Public: false, Open: true, Password: '',
    MaxPlayers: 2, PauseEmpty: true, PingLimit: 0, SpawnPoint: '11699,6901,0', DoLuaChecksum: false,
    VoiceEnable: false, SteamVAC: false, LoginQueueEnabled: false, DenyLoginOnOverloadedServer: false,
    SleepAllowed: false, BackupsOnStart: false, BackupsOnVersionChange: false, RCONPort: PORT + 2, RCONPassword: '',
    Mods: MODS.map((id) => `\\${id}`).join(';'), WorkshopItems: '', Map: 'Muldraugh, KY' };
  write(path.join(data, 'Server/ehrprobe.ini'),
    Object.entries(ini).map(([key, value]) => `${key}=${value}\n`).join(''));
  write(path.join(data, 'Server/ehrprobe_SandboxVars.lua'),
    `SandboxVars = {\n    VERSION = 6,\n    Zombies = 6,\n    DayLength = ${dayLength},\n    StartTime = 2,\n`
      + `    ExtensiveHealthRework = { MedicalWatchLootMultiplier = ${WATCHES} },\n}\n`);
}

// Starts the game's own Java. onText gets what the probes report besides results. The game's own text goes to output.txt.
function java(name, data, memory, mainAndArguments, properties, onText) {
  const env = { ...process.env };
  delete env._JAVA_OPTIONS;
  const child = spawn(path.join(game, 'jre64/bin/java.exe'), ['--enable-native-access=ALL-UNNAMED',
    '--add-exports=java.base/jdk.internal.misc=ALL-UNNAMED', `-Xmx${memory}m`, '-XX:+UseZGC',
    '-XX:-CreateCoredumpOnCrash', '-XX:-OmitStackTraceInFastThrow', `-XX:ErrorFile=${data}/hs_err.log`,
    `-Duser.home=${data}`, ...properties, '-cp', './;projectzomboid.jar', ...mainAndArguments, '-nosteam',
    `-cachedir=${data}`], { cwd: game, env, windowsHide: name === 'server' });
  children.add(child);
  const log = fs.createWriteStream(path.join(data, 'output.txt'), { flags: 'a' });
  let rest = '';
  const read = (chunk) => {
    log.write(chunk);
    const lines = (rest + chunk).split(/\r?\n/);
    rest = lines.pop();
    for (const line of lines) {
      const ours = line.match(/\[EHRPROBE\] (\w+) (.*)/);
      const result = ours?.[2].match(/^RESULT (\w+) (.*?) \| (.*)/);
      if (result) report(result[1], `${ours[1]} ${result[2]}`, result[3]);
      else if (ours) console.log(`     ${ours[1]}: ${ours[2]}`);
      else if (isOurError(line)) report('FAIL', `${name} log`, line.trim());
      onText?.(ours?.[2] ?? '', line);
    }
  };
  for (const stream of [child.stdout, child.stderr]) stream.setEncoding('utf8').on('data', read);
  // "close" comes after the last line of output, "exit" may not.
  child.ended = new Promise((resolve) => { child.on('close', () => { children.delete(child); resolve('ended'); }); });
  return child;
}

// The mod warns when it has to take an older copy of the state. One probe spoils the newer one on purpose.
const isOldCopy = (line) => /WARNING: .*using the second copy of/.test(line);
const isOurError = (line) => !isOldCopy(line) && /\b(ERROR|WARN)|Exception/.test(line)
  && /EHR2|ExtensiveHealth\.|ExtensiveHealthRework\.|EhrProbe|IndoorClimate2|ExtensiveHealthReworkV2|IndoorClimateV2|EHR V2|Evolved V2|Indoor Climate V2/.test(line)
  && !/NoSuchFileException.*(AnimSets|actiongroups)/.test(line);

const startClient = (data, onLine) => java('client', data, 3072,
  ['zombie.gameStates.MainScreenState', ...(hasSound ? [] : ['-nosound']), '-novoip',
    '-console_dot_txt_size_kb=102400'],
  ['-Djava.awt.headless=true', '-Dzomboid.steam=0', '-Dzomboid.znetlog=1',
    '-Dorg.lwjgl.opengl.libname=C:/Windows/System32/opengl32.dll', '-Djava.library.path=win64/;.'], onLine);

const startServer = (data, onLine) => java('server', data, 2048,
  ['zombie.network.GameServer', '-servername', 'ehrprobe', '-ip', '127.0.0.1', '-port', `${PORT}`, '-udpport',
    `${PORT + 1}`, '-adminpassword', randomUUID()], ['-Djava.library.path=./natives/;./natives/win64/;./'], onLine);

async function finished(child, seconds, name) {
  let timer;
  const timeout = new Promise((resolve) => { timer = setTimeout(resolve, seconds * 1000, 'timeout'); });
  if (await Promise.race([child.ended, timeout]) === 'timeout') {
    report('FAIL', name, `still running after ${seconds} s, stopped`);
    child.kill();
    await child.ended;
  }
  clearTimeout(timer);
}

// The saved modData of the first character in players.db: 26 bytes of header, a flag, then the table.
function savedState(data, table, tag) {
  const source = fs.globSync('Saves/**/players.db', { cwd: data })[0];
  const copy = path.join(data, `players-${tag}.db`);
  fs.copyFileSync(path.join(data, source), copy);
  const db = new DatabaseSync(copy, { readOnly: true });
  const row = db.prepare(`SELECT * FROM ${table}`).all()[0];
  db.close();
  const bytes = Buffer.from(row.data);
  let at = 26;
  const readTable = () => {
    const entries = {};
    const count = bytes.readInt32BE(at);
    at += 4;
    for (let i = 0; i < count; i++) {
      const key = readValue();
      entries[key] = readValue();
    }
    return entries;
  };
  const readValue = () => {
    const type = bytes.readInt8(at++);
    if (type === 0) {
      const length = bytes.readInt16BE(at);
      at += 2 + length;
      return bytes.toString('utf8', at - length, at);
    }
    if (type === 1) return bytes.readDoubleBE((at += 8) - 8);
    if (type === 2) return readTable();
    if (type === 3) return bytes.readInt8(at++) !== 0;
    throw new Error(`unknown value type ${type} at ${at}`);
  };
  const modData = bytes.readInt8(at++) ? readTable() : {};
  const state = modData.EHR2;
  return { state, text: state ? JSON.stringify(state) : 'missing' };
}

// The probes about the game itself need not run again with every change of the mod.
const isWhole = !only || only === 'core';
const bodyProbes = only === 'core' ? 'blood p4 health room panel loot'
  : 'p1 p5 cold p3 p4 blood health room panel loot';
const probesOr = (all) => (isWhole ? all : only.replaceAll(',', ' '));
const isOurs = (saved, nonce) => saved?.state?.nonce === nonce;

async function single() {
  const data = path.join(ROOT, '.build/probe/single');
  prepareClient(data);
  configure(data, { mode: 'single', probes: probesOr(`${bodyProbes} p2`), daylength: dayLength, watches: WATCHES,
    x: 11699, y: 6901 });
  const seen = { text: '' };
  const client = startClient(data, (text) => {
    seen.text += `${text}\n`;
    const copy = text.match(/^HOST read (.*)/);
    if (copy) seen[copy[1]] = savedState(data, 'localPlayers', copy[1]);
  });
  await finished(client, 2400, 'single run');
  if (!/^FINISHED$/m.test(seen.text)) report('FAIL', 'single run', 'ended before the last probe was done');
  const nonce = seen.text.match(/^NONCE (.*)/m)?.[1];
  // Every load writes the save again, so its files are looked at first.
  if (nonce) checkDisk(data, seen, nonce);
  if (isWhole && nonce) await loadAgain(data, nonce);
  if (!isWhole && probesOr().split(' ').includes('loot')) await load(data, 'loot');
}

function checkDisk(data, seen, nonce) {
  // The last one: the game also saves when a sleeper wakes up.
  const hours = Number([...seen.text.matchAll(/^SAVING ([\d.]+) h/gm)].at(-1)?.[1]);
  const exit = savedState(data, 'localPlayers', 'exit');
  for (const tag of Object.keys(seen).filter((key) => key.startsWith('autosave'))) {
    report(isOurs(seen[tag], nonce) ? 'PASS' : 'FAIL', `disk ${tag}`, `attacked every 30 ms, on disk: ${seen[tag].text}`);
  }
  report(isOurs(exit, nonce) && Math.abs(exit.state.hours - hours) < 0.001 ? 'PASS' : 'FAIL', 'disk exit',
    `attacked every 30 ms, living state ${hours} h, on disk: ${exit.text}`);
}

// The same world once more, from the menu.
async function load(data, probes) {
  configure(data, { mode: 'load', probes });
  let seen = '';
  const client = startClient(data, (text) => { seen += `${text}\n`; });
  await finished(client, 300, `${probes} run`);
  if (!/^FINISHED$/m.test(seen)) report('FAIL', `${probes} run`, 'ended before the last probe was done');
  return seen;
}

async function loadAgain(data, nonce) {
  // There the character dies, and the next load needs a new one.
  const restored = (await load(data, 'loaded loot death')).match(/^RESTORED (.*)/m)?.[1];
  report(restored === nonce ? 'PASS' : 'FAIL', 'state after loading the save', `${restored}; wanted ${nonce}`);
  await load(data, 'reborn');
}

async function server() {
  const serverData = path.join(ROOT, '.build/probe/server');
  const clientData = path.join(ROOT, '.build/probe/client');
  prepareServer(serverData);
  prepareClient(clientData);
  const saved = {};
  const read = (tag) => { saved[tag] = savedState(serverData, 'networkPlayers', tag); };
  let seen = '';
  let oldCopies = 0;

  // One life of the server process with one client at a time.
  const session = async (probes, lastRequest = 'quit') => {
    configure(serverData, { probes });
    configure(clientData, { mode: 'client', user: USER, password: PASSWORD, port: PORT });
    let up;
    const isUp = new Promise((resolve) => { up = resolve; });
    let pending = '';
    let request = '';
    const host = startServer(serverData, (text, line) => {
      seen += `${text}\n`;
      if (isOldCopy(line)) oldCopies += 1;
      if (line.includes('SERVER STARTED')) up(true);
      const asked = text.match(/^HOST (\w+) ?(.*)/);
      if (asked) request = asked[1];
      if (asked?.[1] === 'read') read(asked[2]);
      else if (asked?.[1] === 'kill') host.kill();
      else if (asked) {
        pending = asked[2];
        host.stdin.write(`${asked[1]}\n`);
      }
      if (line.includes('Saving finish') && pending) {
        // The game writes players.db from a second thread every 0.5 s.
        setTimeout(read, 1500, pending);
        pending = '';
      }
    });
    host.ended.then(() => up(false));
    if (!await isUp) return report('FAIL', 'server start', 'see .build/probe/server/output.txt');
    const hostEnd = finished(host, 3000, 'server run');
    while (children.has(host)) {
      const client = startClient(clientData);
      await Promise.race([client.ended, hostEnd]);
      // Without its server the client only goes back to its menu.
      client.kill();
      await client.ended;
      await new Promise((resolve) => { setTimeout(resolve, 2500); });
    }
    await hostEnd;
    if (request !== lastRequest) report('FAIL', 'server run', `${probes}: ended before the last probe was done`);
  };

  if (!isWhole) return session(probesOr());
  const isLifestyle = mode === 'lifestyle';
  await session(isLifestyle ? 'p2 spoil rejoin' : `${bodyProbes} p2 spoil rejoin`);
  read('quit');
  await session(isLifestyle ? 'restarted' : 'restarted crash', isLifestyle ? 'quit' : 'kill');
  if (!isLifestyle) {
    await session('crashed spoiledcrash', 'kill');
    await session('spoiledcrashed death reborn');
  }

  const nonce = seen.match(/^NONCE (.*)/m)?.[1] ?? 'none';
  const check = (tag, passed, what) => report(passed ? 'PASS' : 'FAIL', `disk ${tag}`, `${what}: ${saved[tag]?.text}`);
  check('quiet', isOurs(saved.quiet, nonce), 'nothing attacked, our state expected');
  check('unguarded', saved.unguarded?.state?.forged === true, 'control without the guard, the forged state expected');
  for (const tag of ['cleared1', 'cleared2', 'cleared3', 'forged1', 'forged2', 'forged3', 'quit']) {
    report('INFO', `disk ${tag}`, `guard on, attacked every 30 ms, on disk: ${saved[tag]?.text}`);
  }
  if (!isLifestyle) check('periodic', isOurs(saved.periodic, nonce), 'attacked for 200 s, the 180 s save, our state expected');
  const restored = [...seen.matchAll(/^RESTORED (.*)/gm)].map((match) => match[1]);
  if (!isLifestyle) check('spoiled', saved.spoiled && !saved.spoiled.state, 'control without the guard, nothing expected');
  report(restored.length === (isLifestyle ? 1 : 2) && restored.every((value) => value === nonce) ? 'PASS' : 'FAIL',
    'state after every restart', `${restored.join(', ')}; wanted ${nonce}`);
  report(oldCopies === (isLifestyle ? 0 : 1) ? 'PASS' : 'FAIL', 'warnings about an older copy', `${oldCopies}`);
  if (isLifestyle && !/^Lifestyle: the real mod$/m.test(seen)) report('FAIL', 'Lifestyle', 'the real mod was not loaded');
}

const stop = () => { for (const child of children) child.kill(); };
process.on('SIGINT', () => { stop(); process.exit(1); });
const began = Date.now();
try {
  await { single, server, lifestyle: server }[mode]();
} finally {
  stop();
}
const failed = results.filter((r) => r.status === 'FAIL');
console.log(`\n${results.filter((r) => r.status === 'PASS').length} passed, ${failed.length} failed, `
  + `${Math.round((Date.now() - began) / 1000)} s`);
process.exitCode = failed.length || !results.length ? 1 : 0;
