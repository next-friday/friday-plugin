import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

interface CmdResult {
  ok: boolean;
  status: number;
  stdout: string;
  stderr: string;
}

interface ParsedArgs {
  flags: Record<string, string | boolean>;
  pos: string[];
}

const BOOL_FLAGS = new Set(['dry-run']);

function runCmd(bin: string, args: string[], cwd?: string): CmdResult {
  const res = spawnSync(bin, args, { cwd, encoding: 'utf8', windowsHide: true });
  return {
    ok: !res.error && res.status === 0,
    status: res.status === null ? 1 : res.status,
    stdout: (res.stdout || '').trim(),
    stderr: (res.stderr || '').trim()
  };
}

function parseArgs(argv: string[]): ParsedArgs {
  const flags: Record<string, string | boolean> = {};
  const pos: string[] = [];
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--') {
      pos.push(...argv.slice(i + 1));
      break;
    }
    if (a.startsWith('--')) {
      const body = a.slice(2);
      const eq = body.indexOf('=');
      if (eq >= 0) {
        const key = body.slice(0, eq);
        const val = body.slice(eq + 1);
        if (BOOL_FLAGS.has(key)) {
          flags[key] = val !== 'false' && val !== '0';
        } else if (val.trim() === '') {
          process.stderr.write(`The flag --${key} needs a value.\n`);
          process.exit(1);
        } else {
          flags[key] = val;
        }
      } else if (BOOL_FLAGS.has(body)) {
        flags[body] = true;
      } else if (i + 1 < argv.length && !argv[i + 1].startsWith('-') && argv[i + 1].trim() !== '') {
        flags[body] = argv[++i];
      } else {
        process.stderr.write(`The flag --${body} needs a value.\n`);
        process.exit(1);
      }
    } else {
      pos.push(a);
    }
  }
  if (typeof flags.dir === 'string' && !(fs.existsSync(flags.dir) && fs.statSync(flags.dir).isDirectory())) {
    process.stderr.write(`The --dir folder does not exist: ${flags.dir}\n`);
    process.exit(1);
  }
  return { flags, pos };
}

interface SemVer {
  major: number;
  minor: number;
  patch: number;
  pre: string;
}

function parseSemVer(v: string): SemVer | null {
  const m = String(v || '').match(/^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-((?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*)(?:\.(?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*))*))?$/);
  if (!m) return null;
  return { major: Number(m[1]), minor: Number(m[2]), patch: Number(m[3]), pre: m[4] || '' };
}

function compareSemVer(a: SemVer, b: SemVer): number {
  if (a.major !== b.major) return a.major - b.major;
  if (a.minor !== b.minor) return a.minor - b.minor;
  if (a.patch !== b.patch) return a.patch - b.patch;
  if (a.pre === b.pre) return 0;
  if (!a.pre) return 1;
  if (!b.pre) return -1;
  const ap = a.pre.split('.');
  const bp = b.pre.split('.');
  const len = Math.max(ap.length, bp.length);
  for (let i = 0; i < len; i++) {
    if (i >= ap.length) return -1;
    if (i >= bp.length) return 1;
    const ai = ap[i];
    const bi = bp[i];
    if (ai === bi) continue;
    const aNum = /^\d+$/.test(ai);
    const bNum = /^\d+$/.test(bi);
    if (aNum && bNum) return Number(ai) - Number(bi);
    if (aNum !== bNum) return aNum ? -1 : 1;
    return ai < bi ? -1 : 1;
  }
  return 0;
}

function cmdBump(argv: string[]): number {
  const { flags, pos } = parseArgs(argv);
  const spec = pos[0];
  if (!spec) {
    process.stderr.write('Usage: node scripts/version.ts bump <patch|minor|major|X.Y.Z> [--dir <path>] [--dry-run]\n');
    return 1;
  }
  const startDir = path.resolve(typeof flags.dir === 'string' ? flags.dir : process.cwd());
  const bumpTop = runCmd('git', ['rev-parse', '--show-toplevel'], startDir);
  const root = bumpTop.ok ? bumpTop.stdout : startDir;
  const pkgPath = path.join(root, 'package.json');
  if (!fs.existsSync(pkgPath)) {
    process.stderr.write(`Missing ${pkgPath}\n`);
    return 1;
  }
  let pkg: { version?: string };
  try {
    pkg = JSON.parse(fs.readFileSync(pkgPath, 'utf8')) as { version?: string };
  } catch (err) {
    process.stderr.write(`Failed to parse ${pkgPath}: ${err instanceof Error ? err.message : String(err)}\n`);
    return 1;
  }
  const curStr = String(pkg.version || '');
  const cur = parseSemVer(curStr);
  if (!cur) {
    process.stderr.write(`Invalid current SemVer in package.json: ${curStr}\n`);
    return 1;
  }
  let nextStr = '';
  if (spec === 'patch') nextStr = cur.pre ? `${cur.major}.${cur.minor}.${cur.patch}` : `${cur.major}.${cur.minor}.${cur.patch + 1}`;
  else if (spec === 'minor') nextStr = `${cur.major}.${cur.minor + 1}.0`;
  else if (spec === 'major') nextStr = `${cur.major + 1}.0.0`;
  else {
    const target = parseSemVer(spec);
    if (!target) {
      process.stderr.write(`Invalid target version: ${spec}. Use patch, minor, major, or X.Y.Z.\n`);
      return 1;
    }
    if (compareSemVer(target, cur) <= 0) {
      process.stderr.write(`Target version ${spec} must be greater than current version ${curStr}.\n`);
      return 1;
    }
    nextStr = spec;
  }

  const touched: string[] = [];
  const dryRun = Boolean(flags['dry-run']);

  const updateJson = (rel: string, mutator: (obj: Record<string, unknown>) => void): void => {
    const p = path.join(root, rel);
    if (!fs.existsSync(p)) return;
    const obj = JSON.parse(fs.readFileSync(p, 'utf8')) as Record<string, unknown>;
    mutator(obj);
    if (!dryRun) fs.writeFileSync(p, `${JSON.stringify(obj, null, 2)}\n`, 'utf8');
    touched.push(rel);
  };

  const replaceText = (rel: string, pattern: RegExp, replacement: string): void => {
    const p = path.join(root, rel);
    if (!fs.existsSync(p)) return;
    const before = fs.readFileSync(p, 'utf8');
    const after = before.replace(pattern, replacement);
    if (after !== before) {
      if (!dryRun) fs.writeFileSync(p, after, 'utf8');
      touched.push(rel);
    }
  };

  updateJson('package.json', (obj) => { obj.version = nextStr; });
  updateJson('package-lock.json', (obj) => {
    obj.version = nextStr;
    const pkgs = obj.packages as Record<string, Record<string, unknown>> | undefined;
    if (pkgs && pkgs['']) pkgs[''].version = nextStr;
  });
  updateJson('plugins/sdlc/.claude-plugin/plugin.json', (obj) => { obj.version = nextStr; });
  updateJson('.claude-plugin/marketplace.json', (obj) => {
    const list = obj.plugins as Array<Record<string, unknown>> | undefined;
    if (Array.isArray(list)) {
      for (const item of list) {
        if (item.name === 'sdlc') item.version = nextStr;
      }
    }
  });
  replaceText('.github/ISSUE_TEMPLATE/bug_report.yml', /(id:\s*version[\s\S]*?placeholder:\s*")[^"]+(")/, `$1${nextStr}$2`);
  replaceText('README.md', /This release is version [0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?\./, `This release is version ${nextStr}.`);
  replaceText('plugins/sdlc/examples/workflows/agent-ci-workflow.yml', /(next-friday\/friday-plugin#v)[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?/, `$1${nextStr}`);
  replaceText('plugins/sdlc/README.md', /This release is version [0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?\./, `This release is version ${nextStr}.`);
  replaceText('plugins/sdlc/docs/install.md', /This release is version [0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?\./, `This release is version ${nextStr}.`);

  const pinRe = /([A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+)@[0-9a-f]{40}(?: # v[0-9A-Za-z.-]+)?/g;
  const livePins = new Map<string, string>();
  const wfDir = path.join(root, '.github', 'workflows');
  if (fs.existsSync(wfDir)) {
    for (const f of fs.readdirSync(wfDir).filter((n) => /\.ya?ml$/.test(n))) {
      for (const m of fs.readFileSync(path.join(wfDir, f), 'utf8').matchAll(pinRe)) {
        if (!livePins.has(m[1])) livePins.set(m[1], m[0]);
      }
    }
  }
  const exDir = 'plugins/sdlc/examples/workflows';
  const pinTargets = [
    ...(fs.existsSync(path.join(root, exDir)) ? fs.readdirSync(path.join(root, exDir)).filter((n) => /\.ya?ml$/.test(n)).map((n) => `${exDir}/${n}`) : []),
    'plugins/sdlc/hooks/templates/agent-evals.md',
    'plugins/sdlc/skills/evals/SKILL.md',
  ];
  for (const rel of pinTargets) {
    const p = path.join(root, rel);
    if (!fs.existsSync(p)) continue;
    const before = fs.readFileSync(p, 'utf8');
    const after = before.replace(pinRe, (whole, action: string) => livePins.get(action) ?? whole);
    if (after !== before) {
      if (!dryRun) fs.writeFileSync(p, after, 'utf8');
      if (!touched.includes(rel)) touched.push(rel);
    }
  }

  const changelogPath = path.join(root, 'CHANGELOG.md');
  if (fs.existsSync(changelogPath)) {
    const cl = fs.readFileSync(changelogPath, 'utf8');
    if (!cl.includes(`## [${nextStr}]`)) {
      const today = new Date().toISOString().slice(0, 10);
      const entry = `## [${nextStr}] - ${today}\n\n### Changed\n\n- Summarize changes in this release.\n\n`;
      const m = cl.match(/^## \[\d/m);
      const idx = m && m.index !== undefined ? m.index : -1;
      const nextCl = idx >= 0 ? `${cl.slice(0, idx)}${entry}${cl.slice(idx)}` : `${cl.trimEnd()}\n\n${entry}`;
      if (!dryRun) fs.writeFileSync(changelogPath, nextCl, 'utf8');
      touched.push('CHANGELOG.md');
    }
  }

  process.stdout.write(`${dryRun ? '[dry-run] ' : ''}Bumped version ${curStr} -> ${nextStr} (${touched.length} files: ${touched.join(', ')})\n`);
  return 0;
}

function cmdVerifyBump(argv: string[]): number {
  const { flags } = parseArgs(argv);
  const baseRef = typeof flags.base === 'string' ? flags.base : 'origin/main';
  if (!baseRef || baseRef.startsWith('-')) {
    process.stderr.write(`Invalid base ref: ${baseRef}\n`);
    return 1;
  }
  const dir = path.resolve(typeof flags.dir === 'string' ? flags.dir : process.cwd());
  const topRes = runCmd('git', ['rev-parse', '--show-toplevel'], dir);
  if (!topRes.ok) {
    process.stderr.write('Not inside a git repository.\n');
    return 1;
  }
  const top = topRes.stdout;
  const baseCheck = runCmd('git', ['rev-parse', '--verify', baseRef], top);
  if (!baseCheck.ok) {
    process.stderr.write(`Base ref "${baseRef}" not found. Fetch it first.\n`);
    return 1;
  }
  const diffRes = runCmd('git', ['diff', '--name-only', `${baseRef}...HEAD`], top);
  if (!diffRes.ok) {
    process.stderr.write(`Could not diff against ${baseRef}.\n`);
    return 1;
  }
  const changed = diffRes.stdout.split(/\r?\n/).filter(Boolean);
  const runtimeRe = /^(plugins\/sdlc\/(skills|agents|hooks|references|examples|types|package\.json|\.claude-plugin\/plugin\.json)|bin\/|types\/|package\.json$|tsconfig[^/]*\.json$)/;
  const mergeBase = runCmd('git', ['merge-base', baseRef, 'HEAD'], top);
  const withoutDev = (rev: string, f: string): string | null => {
    const r = runCmd('git', ['show', `${rev}:${f}`], top);
    if (!r.ok) return null;
    try {
      const obj = JSON.parse(r.stdout) as Record<string, unknown>;
      delete obj.devDependencies;
      return JSON.stringify(obj);
    } catch {
      return null;
    }
  };
  const devOnly = (f: string): boolean => {
    if (!/(^|\/)package\.json$/.test(f) || !mergeBase.ok) return false;
    const before = withoutDev(mergeBase.stdout, f);
    return before !== null && before === withoutDev('HEAD', f);
  };
  const compareBump = (plugin: string, files: string[], fix: string) => {
    const manifest = `plugins/${plugin}/.claude-plugin/plugin.json`;
    const basePlugin = runCmd('git', ['show', `${baseRef}:${manifest}`], top);
    if (!basePlugin.ok) {
      process.stdout.write('Initial plugin introduction on base branch; skipping bump comparison.\n');
      return 0;
    }
    const headPlugin = runCmd('git', ['show', `HEAD:${manifest}`], top);
    if (!headPlugin.ok) {
      process.stderr.write(`HEAD is missing ${manifest}.\n`);
      return 1;
    }
    const baseVerStr = String((JSON.parse(basePlugin.stdout) as { version?: string }).version || '');
    const headVerStr = String((JSON.parse(headPlugin.stdout) as { version?: string }).version || '');
    const baseVer = parseSemVer(baseVerStr);
    const headVer = parseSemVer(headVerStr);
    if (!baseVer || !headVer) {
      process.stderr.write(`Invalid SemVer: base="${baseVerStr}", head="${headVerStr}".\n`);
      return 1;
    }
    if (compareSemVer(headVer, baseVer) <= 0) {
      process.stderr.write(`Version bump required: ${files.length} runtime file(s) changed (${files.slice(0, 5).join(', ')}), but committed HEAD plugin version is still ${headVerStr} (base: ${baseVerStr}).\n`);
      process.stderr.write(`Fix: ${fix}\n`);
      return 1;
    }
    return { baseVerStr, headVerStr, baseVer, headVer };
  };
  const marketplaceMatches = (plugin: string, version: string): boolean => {
    const headMkt = runCmd('git', ['show', 'HEAD:.claude-plugin/marketplace.json'], top);
    if (!headMkt.ok) return true;
    const mkt = JSON.parse(headMkt.stdout) as { plugins?: Array<{ name?: string; version?: string }> };
    const entry = (mkt.plugins || []).find((p) => p.name === plugin);
    if (entry && entry.version === version) return true;
    process.stderr.write(`Committed HEAD marketplace.json version (${entry ? entry.version : 'missing'}) does not match plugin.json (${version}).\n`);
    return false;
  };
  const atelierChanged = changed.filter((f) => /^plugins\/atelier\/(skills|agents|hooks|references|\.claude-plugin)\//.test(f));
  const hasAtelier = runCmd('git', ['cat-file', '-e', 'HEAD:plugins/atelier/.claude-plugin/plugin.json'], top).ok;
  if (atelierChanged.length > 0 && hasAtelier) {
    const atelier = compareBump('atelier', atelierChanged, 'raise the version in plugins/atelier/.claude-plugin/plugin.json and in the atelier entry of .claude-plugin/marketplace.json, and commit.');
    if (atelier === 1) return 1;
    if (atelier !== 0) {
      if (!marketplaceMatches('atelier', atelier.headVerStr)) return 1;
      process.stdout.write(`Atelier version bump verified: ${atelier.baseVerStr} -> ${atelier.headVerStr} (${atelierChanged.length} runtime file(s) changed).\n`);
    }
  }
  const runtimeChanged = changed.filter((f) => runtimeRe.test(f) && !devOnly(f));
  if (runtimeChanged.length === 0) {
    process.stdout.write('No runtime plugin files changed; version bump not required.\n');
    return 0;
  }
  const sdlc = compareBump('sdlc', runtimeChanged, 'run `node scripts/version.ts bump patch` (or `minor` / `major`), update CHANGELOG.md, and commit.');
  if (typeof sdlc === 'number') return sdlc;
  const { baseVerStr, headVerStr, baseVer, headVer } = sdlc;
  if (headVer.major === baseVer.major && headVer.minor === baseVer.minor) {
    const log = runCmd('git', ['log', '--format=%s', `${baseRef}..HEAD`, '--', ...runtimeChanged], top);
    if (!log.ok) {
      process.stderr.write(`Could not read the commits after ${baseRef}.\n`);
      return 1;
    }
    const feat = log.stdout.split(/\r?\n/).find((subject) => /^feat(\(|:|!)/.test(subject));
    const changelog = runCmd('git', ['show', 'HEAD:CHANGELOG.md'], top);
    const entry = changelog.stdout.split(/^## /m).find((part) => part.startsWith(`[${headVerStr}]`)) || '';
    const reason = feat ? `the commit "${feat}"` : /^### Added\s*$/m.test(entry) ? `the Added section of ${headVerStr} in CHANGELOG.md` : '';
    if (reason) {
      process.stderr.write(`Minor bump required: ${reason} adds a feature, but ${baseVerStr} -> ${headVerStr} is a patch bump.\n`);
      process.stderr.write('Fix: run `node scripts/version.ts bump minor`, merge the two CHANGELOG.md entries, and commit.\n');
      return 1;
    }
  }
  const headPkg = runCmd('git', ['show', 'HEAD:package.json'], top);
  const headLock = runCmd('git', ['show', 'HEAD:package-lock.json'], top);
  if (headPkg.ok) {
    const pkgVer = String((JSON.parse(headPkg.stdout) as { version?: string }).version || '');
    if (pkgVer !== headVerStr) {
      process.stderr.write(`Committed HEAD package.json version (${pkgVer}) does not match plugin.json (${headVerStr}).\n`);
      return 1;
    }
  }
  if (headLock.ok) {
    const lockObj = JSON.parse(headLock.stdout) as { version?: string; packages?: Record<string, { version?: string }> };
    const lockVer = String(lockObj.version || '');
    const rootLockVer = String(lockObj.packages?.['']?.version || lockVer);
    if (lockVer !== headVerStr || rootLockVer !== headVerStr) {
      process.stderr.write(`Committed HEAD package-lock.json version (${lockVer}/${rootLockVer}) does not match plugin.json (${headVerStr}).\n`);
      return 1;
    }
  }
  if (!marketplaceMatches('sdlc', headVerStr)) return 1;
  const headWf = runCmd('git', ['show', 'HEAD:plugins/sdlc/examples/workflows/agent-ci-workflow.yml'], top);
  if (headWf.ok) {
    const pin = headWf.stdout.match(/next-friday\/friday-plugin#v([0-9A-Za-z.+-]+)/);
    if (pin && pin[1] !== headVerStr) {
      process.stderr.write(`Committed HEAD agent-ci-workflow.yml pins plugin v${pin[1]}, which does not match plugin.json (${headVerStr}).\n`);
      return 1;
    }
  }
  process.stdout.write(`Version bump verified: ${baseVerStr} -> ${headVerStr} (${runtimeChanged.length} runtime file(s) changed).\n`);
  return 0;
}

const [sub, ...rest] = process.argv.slice(2);
let rc = 1;
if (sub === 'bump') rc = cmdBump(rest);
else if (sub === 'verify-bump') {
  try {
    rc = cmdVerifyBump(rest);
  } catch (err) {
    process.stderr.write(`verify-bump could not read a committed JSON file: ${err instanceof Error ? err.message : String(err)}\n`);
    rc = 1;
  }
} else {
  process.stderr.write('Usage: node scripts/version.ts <bump <patch|minor|major|X.Y.Z> [--dir <path>] [--dry-run] | verify-bump [--base <ref>] [--dir <path>]>\n');
}
process.exit(rc);
