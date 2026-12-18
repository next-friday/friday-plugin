#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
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

interface CopyStats {
  created: string[];
  skipped: string[];
}

interface DoctorCheck {
  name: string;
  ok: boolean;
  required: boolean;
  detail: string;
}

interface GrantData {
  change_ticket?: { id: string; branch: string; expires: number };
  release_approval?: { sha: string; expires: number };
}

function resolvePkgRoot(startDir: string): string {
  let cur = path.resolve(startDir);
  for (let i = 0; i < 6; i++) {
    if (fs.existsSync(path.join(cur, 'plugins', 'sdlc', '.claude-plugin', 'plugin.json'))) return cur;
    const parent = path.dirname(cur);
    if (parent === cur) break;
    cur = parent;
  }
  return path.resolve(startDir, '..');
}

const HERE = path.dirname(fileURLToPath(import.meta.url));
const PKG_ROOT = resolvePkgRoot(HERE);
const PLUGIN_ROOT = path.join(PKG_ROOT, 'plugins', 'sdlc');
const PKG_JSON = JSON.parse(fs.readFileSync(path.join(PKG_ROOT, 'package.json'), 'utf8')) as { version: string };

const IDE_SKILL_DIRS: Record<string, string> = {
  claude: '.claude/skills',
  cursor: '.cursor/skills',
  windsurf: '.windsurf/skills',
  codex: '.agents/skills',
  copilot: '.github/skills'
};

const BOOL_FLAGS = new Set(['no-push', 'force', 'workflows', 'json', 'help', 'version', 'dry-run']);

const STARTER_SDLC_YML = [
  'deploy:',
  '  dev:',
  '    method: manual',
  '    command: echo "replace with dev deploy command"',
  '    gate: engineer',
  '  prod:',
  '    method: ci',
  '    workflow: .github/workflows/promote.yml',
  '    gate: release manager',
  ''
].join('\n');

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

function copyTree(src: string, dst: string, force: boolean, stats: CopyStats): void {
  fs.mkdirSync(dst, { recursive: true });
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    const s = path.join(src, entry.name);
    const d = path.join(dst, entry.name);
    if (entry.name === '.DS_Store') continue;
    if (entry.isDirectory()) {
      copyTree(s, d, force, stats);
    } else if (entry.isFile()) {
      if (fs.existsSync(d) && !force) {
        stats.skipped.push(d);
      } else {
        fs.copyFileSync(s, d);
        if (entry.name.endsWith('.ts') || entry.name.endsWith('.sh')) {
          try { fs.chmodSync(d, 0o755); } catch {}
        }
        stats.created.push(d);
      }
    }
  }
}

function writeIfMissing(target: string, content: string, force: boolean, stats: CopyStats): void {
  fs.mkdirSync(path.dirname(target), { recursive: true });
  if (fs.existsSync(target) && !force) {
    stats.skipped.push(target);
    return;
  }
  fs.writeFileSync(target, content, 'utf8');
  stats.created.push(target);
}

function nodeSupportsNativeTs(verStr: string): boolean {
  const parts = verStr.split('.').map(Number);
  const major = parts[0] || 0;
  const minor = parts[1] || 0;
  if (major > 23) return true;
  if (major === 23) return minor >= 6;
  if (major === 22) return minor >= 18;
  return false;
}

function perlVersionAtLeast514(cwd: string): { ok: boolean; detail: string } {
  const res = runCmd('perl', ['-e', 'print $^V'], cwd);
  if (!res.ok) return { ok: false, detail: 'missing' };
  const m = res.stdout.match(/v?(\d+)\.(\d+)/);
  if (!m) return { ok: false, detail: res.stdout || 'unknown' };
  const maj = Number(m[1]);
  const min = Number(m[2]);
  return { ok: maj > 5 || (maj === 5 && min >= 14), detail: res.stdout };
}

function cmdInit(argv: string[]): number {
  const { flags } = parseArgs(argv);
  const targetDir = path.resolve(typeof flags.dir === 'string' ? flags.dir : process.cwd());
  const rawIde = flags.ide === undefined ? 'claude' : String(flags.ide).toLowerCase();
  const ides = rawIde === 'all' ? Object.keys(IDE_SKILL_DIRS) : rawIde.split(',').map((s) => s.trim()).filter(Boolean);
  if (ides.length === 0) {
    process.stderr.write('Missing --ide value. Use: claude, cursor, windsurf, codex, copilot, or all.\n');
    return 1;
  }
  for (const ide of ides) {
    if (!Object.hasOwn(IDE_SKILL_DIRS, ide)) {
      process.stderr.write(`Unknown --ide "${ide}". Use: claude, cursor, windsurf, codex, copilot, or all.\n`);
      return 1;
    }
  }
  const force = Boolean(flags.force);
  const stats: CopyStats = { created: [], skipped: [] };
  const skillsSrc = path.join(PLUGIN_ROOT, 'skills');
  for (const ide of ides) {
    const destSkills = path.join(targetDir, IDE_SKILL_DIRS[ide]);
    copyTree(skillsSrc, destSkills, force, stats);
  }
  if (ides.includes('claude')) {
    const agentsSrc = path.join(PLUGIN_ROOT, 'agents');
    if (fs.existsSync(agentsSrc)) {
      copyTree(agentsSrc, path.join(targetDir, '.claude', 'agents'), force, stats);
    }
    const rulesSrc = path.join(PLUGIN_ROOT, 'skills', 'install', 'references', 'rules');
    if (fs.existsSync(rulesSrc)) {
      copyTree(rulesSrc, path.join(targetDir, '.claude', 'rules', 'sdlc'), force, stats);
    }
  }
  writeIfMissing(path.join(targetDir, 'sdlc.yml'), STARTER_SDLC_YML, force, stats);
  if (flags.workflows) {
    for (const wfName of ['auto-accept-status.yml', 'artifact-status.yml', 'metrics-report.yml']) {
      const wfSrc = path.join(PLUGIN_ROOT, 'examples', 'workflows', wfName);
      if (fs.existsSync(wfSrc)) {
        writeIfMissing(path.join(targetDir, '.github', 'workflows', wfName), fs.readFileSync(wfSrc, 'utf8'), force, stats);
      }
    }
    const mrSrc = path.join(PLUGIN_ROOT, 'examples', 'scripts', 'metrics-report.sh');
    if (fs.existsSync(mrSrc)) {
      const mrDst = path.join(targetDir, '.github', 'scripts', 'metrics-report.sh');
      writeIfMissing(mrDst, fs.readFileSync(mrSrc, 'utf8'), force, stats);
      if (stats.created.includes(mrDst)) { try { fs.chmodSync(mrDst, 0o755); } catch {} }
    }
  }
  if (flags.json) {
    process.stdout.write(`${JSON.stringify({ ides, targetDir, created: stats.created.length, skipped: stats.skipped.length }, null, 2)}\n`);
  } else {
    process.stdout.write(`Initialized friday-sdlc in ${targetDir}\n`);
    process.stdout.write(`IDEs: ${ides.join(', ')}\n`);
    process.stdout.write(`Files written: ${stats.created.length}, skipped: ${stats.skipped.length}\n`);
    if (ides.includes('claude')) {
      process.stdout.write('Note: PreToolUse and SessionStart hooks activate via `/plugin install sdlc --marketplace next-friday/friday-plugin`.\n');
    }
    process.stdout.write('Next: run `npx github:next-friday/friday-plugin doctor` to check remaining repository controls.\n');
  }
  return 0;
}

function isPlaceholderName(name: string): boolean {
  const text = name.trim();
  if (/^<[^>]+>$/.test(text)) return true;
  const file = path.join(PLUGIN_ROOT, 'hooks', 'config', 'placeholders.txt');
  const lines = fs.existsSync(file) ? fs.readFileSync(file, 'utf8').split(/\r?\n/) : [];
  const value = (key: string) => (lines.find((l) => l.startsWith(`${key}=`)) || '').slice(key.length + 1);
  const exact = value('exact');
  const accepted = value('accepted');
  const prefix = value('prefix');
  if (prefix !== '' && new RegExp(`^${prefix}`, 'i').test(text)) return true;
  return (exact !== '' && new RegExp(exact, 'i').test(text)) || (accepted !== '' && new RegExp(`^(${accepted})$`, 'i').test(text));
}

function codeOwnersCanApprove(repoRoot: string): boolean {
  const file = ['.github/CODEOWNERS', 'CODEOWNERS', 'docs/CODEOWNERS'].map((rel) => path.join(repoRoot, rel)).find((f) => fs.existsSync(f));
  if (!file) return true;
  const owners = new Set(fs.readFileSync(file, 'utf8').split('\n').filter((l) => !/^\s*(#|$)/.test(l)).flatMap((l) => l.trim().split(/\s+/).slice(1)));
  return owners.size >= 2 || [...owners].some((o) => o.includes('/'));
}

function cmdDoctor(argv: string[]): number {
  const { flags } = parseArgs(argv);
  const targetDir = path.resolve(typeof flags.dir === 'string' ? flags.dir : process.cwd());
  const topRes = runCmd('git', ['rev-parse', '--show-toplevel'], targetDir);
  const repoRoot = topRes.ok ? topRes.stdout : targetDir;
  const gitVer = runCmd('git', ['--version'], targetDir);
  const ghVer = runCmd('gh', ['--version'], targetDir);
  const jqVer = runCmd('jq', ['--version'], targetDir);
  const bashVer = runCmd('bash', ['--version'], targetDir);
  const perlInfo = perlVersionAtLeast514(targetDir);
  const nodeOk = nodeSupportsNativeTs(process.versions.node);

  const hookRuntimeOk = bashVer.ok && perlInfo.ok && jqVer.ok;
  const perlDetail = perlInfo.ok ? perlInfo.detail : `${perlInfo.detail} (need >= 5.14)`;
  const jqDetail = jqVer.ok ? 'ok' : 'missing (gate.sh needs it under both engines)';
  const runtimeDetail = `bash=${bashVer.ok ? 'ok' : 'missing'} perl=${perlDetail} jq=${jqDetail}; gate.sh, stop.sh and suppression.pl always run under bash and perl, also with SDLC_HOOK_ENGINE=ts`;
  const exists = (rel: string): boolean => fs.existsSync(path.join(repoRoot, rel));

  const checks: DoctorCheck[] = [
    { name: 'node >= 22.18', ok: nodeOk, required: true, detail: `v${process.versions.node}` },
    { name: 'git', ok: gitVer.ok, required: true, detail: gitVer.stdout || 'missing' },
    { name: 'hook runtime', ok: hookRuntimeOk, required: true, detail: runtimeDetail },
    { name: 'gh', ok: ghVer.ok, required: false, detail: ghVer.ok ? 'installed' : 'missing; the deploy, pull request and release steps use it' },
    { name: 'sdlc.yml', ok: exists('sdlc.yml'), required: false, detail: 'deploy path declaration; with SDLC_HOOK_SCOPE=repo, the workflow hooks stay inactive without it, intent/, incidents/ and .claude/protected-paths' },
    { name: 'CLAUDE.md or AGENTS.md', ok: exists('CLAUDE.md') || exists('AGENTS.md'), required: false, detail: 'project guide; the Check command comes from it' },
    { name: 'REVIEW.md', ok: exists('REVIEW.md'), required: false, detail: 'review rubric' },
    { name: 'bands.yaml', ok: exists('bands.yaml'), required: false, detail: 'control bands and approved runbooks' },
    { name: '.claude/protected-paths', ok: exists('.claude/protected-paths'), required: false, detail: 'protected and ticketed globs' },
    { name: '.github/CODEOWNERS', ok: exists('.github/CODEOWNERS') || exists('CODEOWNERS'), required: false, detail: 'code owner review routing' },
    { name: 'auto-accept-status.yml', ok: !exists('.github/workflows/artifact-status.yml') || exists('.github/workflows/auto-accept-status.yml'), required: false, detail: 'artifact-status.yml needs it, or an approval never accepts an intent or spec and only the accept command does' },
    { name: 'two code owners', ok: codeOwnersCanApprove(repoRoot), required: false, detail: 'GitHub does not let an author approve their own pull request, so a sole code owner accepts their own intent or spec only with the accept command' }
  ];
  const warnings = checks.filter((c) => !c.ok && !c.required);
  const passed = checks.filter((c) => c.ok).length;
  if (flags.json) {
    process.stdout.write(`${JSON.stringify({ repoRoot, passed, total: checks.length, warnings: warnings.map((c) => c.name), checks }, null, 2)}\n`);
  } else {
    process.stdout.write(`friday-sdlc doctor (${repoRoot})\n`);
    for (const c of checks) {
      process.stdout.write(`  [${c.ok ? 'PASS' : c.required ? 'FAIL' : 'WARN'}] ${c.name} - ${c.detail}\n`);
    }
    process.stdout.write(`Score: ${passed}/${checks.length}\n`);
    if (warnings.length > 0) {
      const installable = warnings.filter((c) => c.name !== 'two code owners');
      const install = installable.length > 0 ? ` Run /sdlc:install to create ${installable.map((c) => c.name).join(', ')}.` : '';
      const owners = installable.length < warnings.length ? ' /sdlc:install does not add a code owner. Name a second code owner in CODEOWNERS, or accept each intent and spec with npx github:next-friday/friday-plugin accept.' : '';
      process.stdout.write(`Warnings (${warnings.length}): ${warnings.map((c) => c.name).join(', ')}.${install}${owners} These warnings do not change the exit code.\n`);
    }
  }
  return checks.every((c) => c.ok || !c.required) ? 0 : 1;
}

function refuseClaudeSession(cmdName: string): boolean {
  if (process.env.CLAUDECODE && process.env.CLAUDECODE.length > 0) {
    process.stderr.write(`Refused: ${cmdName} must be run by a human outside Claude Code.\n`);
    return true;
  }
  return false;
}

function formatUtcMinute(dateObj: Date): string {
  const pad = (n: number): string => String(n).padStart(2, '0');
  return `${dateObj.getUTCFullYear()}-${pad(dateObj.getUTCMonth() + 1)}-${pad(dateObj.getUTCDate())} ${pad(dateObj.getUTCHours())}:${pad(dateObj.getUTCMinutes())}`;
}

function parseUtcMinute(stamp: string): number {
  const m = stamp.match(/^(\d{4})-(\d{2})-(\d{2})\s+(\d{2}):(\d{2})$/);
  if (!m) return NaN;
  return Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]));
}

function buildAcceptHeader(kind: string, slug: string): string {
  if (kind === 'plan') return 'docs(plan): accept plan';
  const cleanSlug = slug.toLowerCase().replace(/[^a-z0-9._-]/g, '-').replace(/[.-]+$/, '');
  const maxSlug = Math.max(4, 50 - 'accept '.length);
  return `docs(${kind}): accept ${cleanSlug.slice(0, maxSlug).replace(/[.-]+$/, '') || kind}`;
}

function cmdAccept(argv: string[]): number {
  if (refuseClaudeSession('accept')) return 2;
  const { flags, pos } = parseArgs(argv);
  const kind = pos[0];
  const second = (pos[1] || '').trim();
  if (kind !== 'intent' && kind !== 'spec' && kind !== 'plan') {
    process.stderr.write('Usage: friday-sdlc accept <intent|spec|plan> [second-approver] [--no-push] [--dir <path>]\n');
    return 1;
  }
  const cwd = path.resolve(typeof flags.dir === 'string' ? flags.dir : process.cwd());
  const topRes = runCmd('git', ['rev-parse', '--show-toplevel'], cwd);
  if (!topRes.ok) {
    process.stderr.write('Not inside a git repository.\n');
    return 1;
  }
  const top = topRes.stdout;
  const brRes = runCmd('git', ['symbolic-ref', '--short', 'HEAD'], top);
  if (!brRes.ok || !brRes.stdout) {
    process.stderr.write('HEAD is detached. Switch to your <slug> branch first.\n');
    return 1;
  }
  const slug = brRes.stdout;
  if (slug === 'main' || slug === 'master' || slug === 'trunk' || slug.includes('/')) {
    process.stderr.write(`Refused: switch to a flat <slug> change branch instead of "${slug}".\n`);
    return 1;
  }
  if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(slug)) {
    process.stderr.write(`Refused: the branch "${slug}" is not a slug of lowercase words joined by single hyphens.\n`);
    return 1;
  }
  const hasOrigin = runCmd('git', ['remote', 'get-url', 'origin'], top).ok;
  if (!flags['no-push'] && hasOrigin) {
    const remoteExists = runCmd('git', ['ls-remote', '--exit-code', '--heads', 'origin', slug], top).ok;
    if (remoteExists) {
      const pullRes = runCmd('git', ['pull', '--ff-only', 'origin', slug], top);
      if (!pullRes.ok) {
        process.stderr.write(`${pullRes.stderr || pullRes.stdout}\n`);
        return 1;
      }
    }
  }
  const rel = `intent/${slug}/${kind}.md`;
  const target = path.join(top, rel);
  if (!fs.existsSync(target)) {
    process.stderr.write(`Missing artifact: ${rel}\n`);
    return 1;
  }
  const who = (process.env.SDLC_APPROVER || runCmd('git', ['config', 'user.name'], top).stdout || '').trim();
  if (!who || /[\r\n]/.test(who) || isPlaceholderName(who)) {
    process.stderr.write('Set a real name in SDLC_APPROVER or git config user.name before accepting.\n');
    return 1;
  }
  if (second && (/[\r\n]/.test(second) || isPlaceholderName(second))) {
    process.stderr.write('Second approver must be a real single-line name.\n');
    return 1;
  }
  const approver = second ? `${who} and ${second}` : who;
  const origText = fs.readFileSync(target, 'utf8');
  let text = origText;
  if (kind === 'intent' || kind === 'spec') {
    const prefix = kind === 'intent' ? 'Author:' : 'From:';
    const statusLine = (text.match(new RegExp(`^${prefix}.*$`, 'im')) || [''])[0];
    if (/\bStatus:\s*closed\b/i.test(statusLine)) {
      process.stderr.write(`Refused: ${rel} has Status: closed.\n`);
      return 1;
    }
    const re = new RegExp(`^(${prefix}[^\\r\\n]*?\\bStatus:\\s*)[^\\r\\n]*$`, 'im');
    if (!re.test(text)) {
      process.stderr.write(`Could not find ${prefix} ... Status: line in ${rel}.\n`);
      return 1;
    }
    text = text.replace(re, (_m, p1: string) => `${p1}accepted by ${approver}.`);
  } else {
    const prevMatch = text.match(/^Accepted by:.*on\s+(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2})\./m);
    let nowMs = Date.now();
    if (prevMatch) {
      const prevMs = parseUtcMinute(prevMatch[1]);
      if (Number.isFinite(prevMs) && Math.floor(nowMs / 60_000) <= Math.floor(prevMs / 60_000)) {
        nowMs = prevMs + 60_000;
      }
    }
    const stamp = formatUtcMinute(new Date(nowMs));
    const line = `Accepted by: ${approver} on ${stamp}.`;
    if (/^Accepted by:/m.test(text)) {
      text = text.replace(/^Accepted by:[^\r\n]*$/m, () => line);
    } else {
      text = `${text.replace(/\s*$/, '')}\n\n${line}\n`;
    }
  }
  fs.writeFileSync(target, text, 'utf8');
  const rollbackAccept = (): void => {
    fs.writeFileSync(target, origText, 'utf8');
    runCmd('git', ['reset', 'HEAD', '--', rel], top);
  };
  const addRes = runCmd('git', ['add', '--', rel], top);
  if (!addRes.ok) {
    rollbackAccept();
    process.stderr.write(`${addRes.stderr}\n`);
    return 1;
  }
  const header = buildAcceptHeader(kind, slug);
  const commitRes = runCmd('git', ['commit', '-m', header, '--', rel], top);
  if (!commitRes.ok) {
    rollbackAccept();
    process.stderr.write(`${commitRes.stderr || commitRes.stdout}\n`);
    return 1;
  }
  if (!flags['no-push'] && hasOrigin) {
    const pushRes = runCmd('git', ['push', '-u', 'origin', slug], top);
    if (!pushRes.ok) {
      process.stderr.write(`${pushRes.stderr || pushRes.stdout}\n`);
      process.stderr.write(`The accept commit exists locally in ${top} but is not pushed.\n`);
      process.stderr.write(`Retry the push: git -C "${top}" push -u origin ${slug}\n`);
      const undoNote = kind === 'plan' ? `remove the Accepted by: line from ${rel}` : `set the Status: line in ${rel} back to its earlier value`;
      process.stderr.write(`Undo the commit: git -C "${top}" reset --soft HEAD~1 && git -C "${top}" restore --staged -- ${rel}, then ${undoNote}\n`);
      return 1;
    }
  }
  process.stdout.write(`Accepted ${rel} as ${approver} (${header}).\n`);
  return 0;
}

function cmdGrant(argv: string[]): number {
  if (refuseClaudeSession('grant')) return 2;
  const { flags, pos } = parseArgs(argv);
  const action = pos[0];
  const cwd = path.resolve(typeof flags.dir === 'string' ? flags.dir : process.cwd());
  const topRes = runCmd('git', ['rev-parse', '--show-toplevel'], cwd);
  const gCommon = runCmd('git', ['rev-parse', '--git-common-dir'], cwd);
  const gdRes = gCommon.ok && gCommon.stdout ? gCommon : runCmd('git', ['rev-parse', '--git-dir'], cwd);
  if (!topRes.ok || !gdRes.ok) {
    process.stderr.write('Not inside a git repository.\n');
    return 1;
  }
  const top = topRes.stdout;
  const gitDir = path.isAbsolute(gdRes.stdout) ? gdRes.stdout : path.resolve(cwd, gdRes.stdout);
  const grantFile = path.join(gitDir, 'sdlc-grant.json');
  const readGrant = (): GrantData => {
    try {
      const value: unknown = JSON.parse(fs.readFileSync(grantFile, 'utf8'));
      return value && typeof value === 'object' && !Array.isArray(value) ? (value as GrantData) : {};
    } catch {
      return {};
    }
  };

  if (action === 'revoke') {
    const kindMap: Record<string, keyof GrantData> = { ticket: 'change_ticket', release: 'release_approval' };
    const named = pos[1];
    if (named !== undefined && !Object.hasOwn(kindMap, named)) {
      process.stderr.write('Usage: friday-sdlc grant revoke [ticket|release]\n');
      return 1;
    }
    if (fs.existsSync(grantFile)) {
      let kept: GrantData = {};
      if (named !== undefined) {
        kept = readGrant();
        delete kept[kindMap[named]];
      }
      if (Object.keys(kept).length === 0) {
        fs.unlinkSync(grantFile);
      } else {
        const tmpGrant = path.join(gitDir, `.sdlc-grant.${process.pid}.${Date.now()}.tmp`);
        fs.writeFileSync(tmpGrant, `${JSON.stringify(kept, null, 2)}\n`, { encoding: 'utf8', mode: 0o600 });
        fs.renameSync(tmpGrant, grantFile);
      }
    }
    process.stdout.write(named === undefined ? 'Revoked active sdlc grants.\n' : `Revoked the ${named} grant.\n`);
    return 0;
  }
  if (action === 'status') {
    if (!fs.existsSync(grantFile)) {
      process.stdout.write('No active sdlc grants.\n');
      return 0;
    }
    const live = readGrant();
    const nowSec = Math.floor(Date.now() / 1000);
    for (const key of Object.keys(live) as (keyof GrantData)[]) {
      const entry = live[key] as { expires?: number } | undefined;
      if (!entry || typeof entry.expires !== 'number' || entry.expires < nowSec) delete live[key];
    }
    process.stdout.write(Object.keys(live).length ? `${JSON.stringify(live, null, 2)}\n` : 'No active sdlc grants.\n');
    return 0;
  }
  let data: GrantData = {};
  if (fs.existsSync(grantFile)) {
    data = readGrant();
  }
  const writeGrantAtomic = (obj: GrantData): void => {
    const tmpGrant = path.join(gitDir, `.sdlc-grant.${process.pid}.${Date.now()}.tmp`);
    fs.writeFileSync(tmpGrant, `${JSON.stringify(obj, null, 2)}\n`, { encoding: 'utf8', mode: 0o600 });
    fs.renameSync(tmpGrant, grantFile);
  };
  const now = Math.floor(Date.now() / 1000);
  if (action === 'ticket') {
    const id = (pos[1] || '').trim();
    const mins = pos[2] === undefined ? 30 : /^[1-9][0-9]*$/.test(pos[2]) ? Number(pos[2]) : NaN;
    if (!id || id.startsWith('-') || /[\x00-\x1f\x7f]/.test(id) || !Number.isInteger(mins) || mins < 1 || mins > 1440) {
      process.stderr.write('Usage: friday-sdlc grant ticket <TICKET-ID> [minutes (1-1440)]\n');
      return 1;
    }
    const brRes = runCmd('git', ['symbolic-ref', '--short', 'HEAD'], top);
    if (!brRes.ok || !brRes.stdout) {
      process.stderr.write('Refused: HEAD is detached. Switch to a branch before granting a change ticket.\n');
      return 1;
    }
    const branch = brRes.stdout;
    data.change_ticket = { id, branch, expires: now + mins * 60 };
    writeGrantAtomic(data);
    process.stdout.write(`Granted ticket ${id} on branch ${branch} for ${mins} minutes.\n`);
    return 0;
  }
  if (action === 'release') {
    const rawSha = pos[1] === undefined ? 'HEAD' : pos[1].trim();
    const mins = pos[2] === undefined ? 15 : /^[1-9][0-9]*$/.test(pos[2]) ? Number(pos[2]) : NaN;
    if (!rawSha || rawSha.startsWith('-') || !Number.isInteger(mins) || mins < 1 || mins > 1440) {
      process.stderr.write('Usage: friday-sdlc grant release [commit-sha] [minutes (1-1440)]\n');
      return 1;
    }
    const resolved = runCmd('git', ['rev-parse', '--verify', `${rawSha}^{commit}`], top);
    if (!resolved.ok || !/^[0-9a-f]{40}$/i.test(resolved.stdout)) {
      process.stderr.write(`Commit not found: ${rawSha}\n`);
      return 1;
    }
    const sha = resolved.stdout.toLowerCase();
    data.release_approval = { sha, expires: now + mins * 60 };
    writeGrantAtomic(data);
    process.stdout.write(`Granted release approval for ${sha} for ${mins} minutes.\n`);
    return 0;
  }
  process.stderr.write('Usage: friday-sdlc grant <ticket <id> [min] | release [sha] [min] | revoke [ticket|release] | status>\n');
  return 1;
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
    process.stderr.write('Usage: friday-sdlc bump <patch|minor|major|X.Y.Z> [--dir <path>] [--dry-run]\n');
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
  const runtimeRe = /^(plugins\/sdlc\/(skills|agents|hooks|references|examples|package\.json|\.claude-plugin\/plugin\.json)|bin\/|types\/|package\.json$|tsconfig[^/]*\.json$)/;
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
  const runtimeChanged = changed.filter((f) => runtimeRe.test(f) && !devOnly(f));
  if (runtimeChanged.length === 0) {
    process.stdout.write('No runtime plugin files changed; version bump not required.\n');
    return 0;
  }
  const basePlugin = runCmd('git', ['show', `${baseRef}:plugins/sdlc/.claude-plugin/plugin.json`], top);
  if (!basePlugin.ok) {
    process.stdout.write('Initial plugin introduction on base branch; skipping bump comparison.\n');
    return 0;
  }
  const headPlugin = runCmd('git', ['show', 'HEAD:plugins/sdlc/.claude-plugin/plugin.json'], top);
  if (!headPlugin.ok) {
    process.stderr.write('HEAD is missing plugins/sdlc/.claude-plugin/plugin.json.\n');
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
    process.stderr.write(`Version bump required: ${runtimeChanged.length} runtime file(s) changed (${runtimeChanged.slice(0, 5).join(', ')}), but committed HEAD plugin version is still ${headVerStr} (base: ${baseVerStr}).\n`);
    process.stderr.write('Fix: run `node bin/friday-sdlc.ts bump patch` (or `minor` / `major`), update CHANGELOG.md, and commit.\n');
    return 1;
  }
  const headPkg = runCmd('git', ['show', 'HEAD:package.json'], top);
  const headLock = runCmd('git', ['show', 'HEAD:package-lock.json'], top);
  const headMkt = runCmd('git', ['show', 'HEAD:.claude-plugin/marketplace.json'], top);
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
  if (headMkt.ok) {
    const mkt = JSON.parse(headMkt.stdout) as { plugins?: Array<{ name?: string; version?: string }> };
    const entry = (mkt.plugins || []).find((p) => p.name === 'sdlc');
    if (!entry || entry.version !== headVerStr) {
      process.stderr.write(`Committed HEAD marketplace.json version (${entry ? entry.version : 'missing'}) does not match plugin.json (${headVerStr}).\n`);
      return 1;
    }
  }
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
if (sub === '--version' || sub === '-v') {
  process.stdout.write(`${PKG_JSON.version}\n`);
  process.exit(0);
}
const flagArgs = rest.includes('--') ? rest.slice(0, rest.indexOf('--')) : rest;
if (!sub || sub === '--help' || sub === '-h' || flagArgs.includes('--help') || flagArgs.includes('-h')) {
  process.stdout.write([
    `friday-sdlc v${PKG_JSON.version}`,
    '',
    'Commands:',
    '  init        [--ide claude|cursor|windsurf|codex|copilot|all] [--dir <path>] [--workflows] [--force] [--json]',
    '  doctor      [--dir <path>] [--json]',
    '  accept      <intent|spec|plan> [second-approver] [--no-push] [--dir <path>]',
    '  grant       <ticket <id> [min] | release [sha] [min] | revoke [ticket|release] | status> [--dir <path>]',
    '  bump        <patch|minor|major|X.Y.Z> [--dir <path>] [--dry-run]',
    '  verify-bump [--base <ref>] [--dir <path>]',
    ''
  ].join('\n'));
  process.exit(0);
}

let rc = 1;
if (sub === 'init') rc = cmdInit(rest);
else if (sub === 'doctor') rc = cmdDoctor(rest);
else if (sub === 'accept') rc = cmdAccept(rest);
else if (sub === 'grant') rc = cmdGrant(rest);
else if (sub === 'bump') rc = cmdBump(rest);
else if (sub === 'verify-bump') {
  try {
    rc = cmdVerifyBump(rest);
  } catch (err) {
    process.stderr.write(`verify-bump could not read a committed JSON file: ${err instanceof Error ? err.message : String(err)}\n`);
    rc = 1;
  }
}
else {
  process.stderr.write(`Unknown command: ${sub}. Run \`friday-sdlc --help\`.\n`);
  rc = 1;
}
process.exit(rc);
