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

const BOOL_FLAGS = new Set(['no-push', 'force', 'workflows', 'json', 'help', 'version']);

const STARTER_SDLC_YML = [
  'deploy:',
  '  dev:',
  '    method: manual',
  '    command: <dev deploy command>',
  '    gate: engineer',
  '  prod:',
  '    method: ci',
  '    workflow: .github/workflows/promote.yml',
  '    gate: release manager',
  'roles:',
  '  product_owner:',
  '  engineer:',
  '  tech_lead:',
  '  policy_owner:',
  '  service_owner:',
  '  release_manager:',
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
  const rawIde = flags.ide === undefined ? '' : String(flags.ide).toLowerCase();
  const ides = rawIde === 'all' ? Object.keys(IDE_SKILL_DIRS).filter((k) => k !== 'claude') : rawIde.split(',').map((s) => s.trim()).filter(Boolean);
  if (flags.ide !== undefined && ides.length === 0) {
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
    for (const wfName of ['metrics-report.yml']) {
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

const RULES_DIR = '.claude/rules/sdlc';
const SETTINGS_FILE = '.claude/settings.json';

function guideWithBlock(text: string, block: string): string | null {
  const start = '<!-- sdlc-plugin:start';
  const end = '<!-- sdlc-plugin:end -->';
  const from = text.indexOf(start);
  const to = text.indexOf(end);
  if (from !== text.lastIndexOf(start) || to !== text.lastIndexOf(end)) return null;
  const eol = text.includes('\r\n') ? '\r\n' : '\n';
  const body = block.trim().replace(/\r?\n/g, eol);
  if (from < 0 && to < 0) return `${text.trimEnd()}${eol}${eol}${body}${eol}`;
  if (from < 0 || to < from) return null;
  return text.slice(0, from) + body + text.slice(to + end.length);
}

function cmdUpdate(argv: string[]): number {
  const { flags } = parseArgs(argv);
  const top = runCmd('git', ['rev-parse', '--show-toplevel'], path.resolve(typeof flags.dir === 'string' ? flags.dir : process.cwd()));
  if (!top.ok) {
    process.stderr.write('Stopped: this folder is not a git repository, so the update cannot tell which files you changed.\n');
    return 1;
  }
  const root = fs.realpathSync(top.stdout);
  const at = (rel: string): string => path.join(root, rel);
  const read = (file: string): string => fs.readFileSync(file, 'utf8');
  if (!fs.existsSync(at('sdlc.yml')) && !fs.existsSync(at(RULES_DIR))) {
    process.stderr.write('Stopped: this repository has no sdlc.yml and no .claude/rules/sdlc/. Run /sdlc:install setup in Claude Code first.\n');
    return 1;
  }

  const tag = `v${PKG_JSON.version}`;
  const settings = fs.existsSync(at(SETTINGS_FILE)) ? read(at(SETTINGS_FILE)) : '{}';
  const pinPattern = /("friday-plugins"\s*:\s*\{[\s\S]*?"ref"\s*:\s*")([^"]*)(")/;
  let source: { repo?: string; url?: string; ref?: string } = {};
  try {
    source = JSON.parse(settings)?.extraKnownMarketplaces?.['friday-plugins']?.source ?? {};
  } catch {
    process.stderr.write(`Stopped: ${SETTINGS_FILE} is not valid JSON.\n`);
    return 1;
  }
  const pin = source.ref ?? '';
  const pinned = /^v\d+\.\d+\.\d+$/.test(pin);
  if (pinned && settings.match(pinPattern)?.[2] !== pin) {
    process.stderr.write(`Stopped: the update cannot find the line that sets "ref" to ${pin} in ${SETTINGS_FILE}.\n`);
    return 1;
  }
  if (pinned && pin.localeCompare(tag, 'en', { numeric: true }) > 0) {
    process.stderr.write(`Stopped: this repository uses ${pin}, and this command is the older ${tag}. Run npx github:next-friday/friday-plugin#${pin} update.\n`);
    return 1;
  }
  if (pinned && pin !== tag) {
    const url = source.repo ? `https://github.com/${source.repo}` : source.url ?? '';
    if (!runCmd('git', ['ls-remote', '--exit-code', '--tags', '--', url, `refs/tags/${tag}`], root).ok) {
      process.stderr.write(`Stopped: the update cannot find the release ${tag} at ${url}. Nothing changed. Check the network, or wait until the release is published.\n`);
      return 1;
    }
  }

  const changed: string[] = [];
  const kept: string[] = [];
  const keepReason = (rel: string): string => {
    const file = fs.lstatSync(at(rel), { throwIfNoEntry: false });
    if (file && !file.isFile()) return 'it is not a regular file';
    const status = runCmd('git', ['status', '--porcelain', ...(file ? ['--ignored'] : []), '--', rel], root);
    if (!status.ok) return 'git cannot read its status';
    if (status.stdout.startsWith('!!')) return 'git ignores it, so git cannot restore your text';
    return status.stdout === '' ? '' : 'it has changes that you did not commit';
  };
  const put = (rel: string, content: string): void => {
    const current = fs.existsSync(at(rel)) ? read(at(rel)) : null;
    if (current !== null && current.replaceAll('\r\n', '\n') === content.replaceAll('\r\n', '\n')) return;
    const reason = keepReason(rel);
    if (reason) {
      kept.push(`${rel}: ${reason}`);
      return;
    }
    fs.mkdirSync(path.dirname(at(rel)), { recursive: true });
    fs.writeFileSync(at(rel), content, 'utf8');
    changed.push(rel);
  };

  const references = path.join(PLUGIN_ROOT, 'skills', 'install', 'references');
  const optional = path.join(PLUGIN_ROOT, 'examples', 'rules');
  for (const name of fs.readdirSync(path.join(references, 'rules'))) put(`${RULES_DIR}/${name}`, read(path.join(references, 'rules', name)));
  for (const name of fs.readdirSync(optional)) {
    if (fs.existsSync(at(`${RULES_DIR}/${name}`))) put(`${RULES_DIR}/${name}`, read(path.join(optional, name)));
  }

  const guide = ['CLAUDE.md', 'AGENTS.md'].find((name) => fs.existsSync(at(name)));
  if (guide) {
    const rel = path.relative(root, fs.realpathSync(at(guide))).split(path.sep).join('/');
    const next = guideWithBlock(read(at(guide)), read(path.join(references, 'guide-block.md')).replace('<version>', PKG_JSON.version));
    if (next === null) kept.push(`${guide}: the sdlc-plugin start and end markers do not form one pair`);
    else if (rel.startsWith('../')) kept.push(`${guide}: it links to a file outside this repository`);
    else put(rel, next);
  }

  const inClaude = Boolean(process.env.CLAUDECODE);
  const pinWaits = pinned && pin !== tag && (kept.length > 0 || inClaude);
  if (pinned && pin !== tag && !pinWaits) put(SETTINGS_FILE, settings.replace(pinPattern, `$1${tag}$3`));

  for (const rel of changed) process.stdout.write(`Updated ${rel}\n`);
  for (const line of kept) process.stdout.write(`Kept ${line}\n`);
  if (!guide) process.stdout.write('No CLAUDE.md or AGENTS.md exists. Run /sdlc:project-guide to write one, then run the update again.\n');
  if (pin && !pinned) process.stdout.write(`${SETTINGS_FILE} follows ${pin}, which is not a release, so the update leaves it.\n`);
  if (kept.length > 0) {
    process.stdout.write(`Not finished. Commit or undo your changes in each kept file, then run the update again.${pinned && pin !== tag ? ` The version stays ${pin} until then.` : ''}\n`);
    return 1;
  }
  if (pinWaits) {
    process.stdout.write(`Not finished. An agent does not edit ${SETTINGS_FILE}. Commit and push the other files, and open the pull request. A person changes "ref" from ${pin} to ${tag} on that branch: they edit the file on the GitHub website, or run the same command in their own terminal.\n`);
    return 1;
  }
  if (changed.length === 0) {
    process.stdout.write(`This repository already matches ${tag}.\n`);
    return 0;
  }
  const files = [RULES_DIR, guide, SETTINGS_FILE].filter((rel) => rel !== undefined && fs.existsSync(at(rel))).join(' ');
  process.stdout.write(`This repository now matches ${tag}. Commit the files together from your own terminal, then open a pull request:\n`);
  process.stdout.write(`  git switch -c sdlc-${PKG_JSON.version.replaceAll('.', '-')} && git add ${files} && git commit -m "chore(sdlc): move plugin to ${PKG_JSON.version}"\n`);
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

const RETIRED_WORKFLOWS = ['.github/workflows/artifact-status.yml', '.github/workflows/auto-accept-status.yml'];

function cmdDoctor(argv: string[]): number {
  const { flags } = parseArgs(argv);
  const targetDir = path.resolve(typeof flags.dir === 'string' ? flags.dir : process.cwd());
  const topRes = runCmd('git', ['rev-parse', '--show-toplevel'], targetDir);
  const repoRoot = topRes.ok ? topRes.stdout : targetDir;
  const gitVer = runCmd('git', ['--version'], targetDir);
  const ghVer = runCmd('gh', ['auth', 'status'], targetDir);
  const jqVer = runCmd('jq', ['--version'], targetDir);
  const bashVer = runCmd('bash', ['--version'], targetDir);
  const perlInfo = perlVersionAtLeast514(targetDir);
  const nodeOk = nodeSupportsNativeTs(process.versions.node);

  const exists = (rel: string): boolean => fs.existsSync(path.join(repoRoot, rel));

  const checks: DoctorCheck[] = [
    { name: 'node >= 22.18', ok: nodeOk, required: true, detail: `v${process.versions.node}` },
    { name: 'git', ok: gitVer.ok, required: true, detail: gitVer.stdout || 'missing' },
    { name: 'bash', ok: bashVer.ok, required: true, detail: bashVer.ok ? 'ok' : 'missing; every hook runs under bash' },
    { name: 'perl >= 5.14', ok: perlInfo.ok, required: false, detail: perlInfo.ok ? perlInfo.detail : `${perlInfo.detail}; without it the commit hook and the suppression gate allow every action` },
    { name: 'jq', ok: jqVer.ok, required: false, detail: jqVer.ok ? 'ok' : 'missing; without it the write hook runs only the secrets check' },
    { name: 'gh', ok: ghVer.ok, required: false, detail: ghVer.ok ? 'signed in' : 'missing or not signed in (gh auth login); the deploy, pull request and release steps use it' },
    { name: 'sdlc.yml', ok: exists('sdlc.yml'), required: false, detail: 'deploy path declaration; with SDLC_HOOK_SCOPE=repo, the workflow hooks stay inactive without it, intent/, incidents/ and .claude/protected-paths' },
    { name: 'CLAUDE.md or AGENTS.md', ok: exists('CLAUDE.md') || exists('AGENTS.md'), required: false, detail: 'project guide; the Check command comes from it' },
    { name: 'REVIEW.md', ok: exists('REVIEW.md'), required: false, detail: 'review rubric' },
    { name: 'bands.yaml', ok: exists('bands.yaml'), required: false, detail: 'control bands and approved runbooks' },
    { name: '.claude/protected-paths', ok: exists('.claude/protected-paths'), required: false, detail: 'protected and ticketed globs' },
    { name: '.github/CODEOWNERS', ok: exists('.github/CODEOWNERS') || exists('CODEOWNERS'), required: false, detail: 'code owner review routing' },
    { name: 'retired status workflows', ok: !RETIRED_WORKFLOWS.some(exists), required: true, detail: RETIRED_WORKFLOWS.some(exists) ? `a repository admin removes the required check from the branch ruleset, then a pull request deletes ${RETIRED_WORKFLOWS.filter(exists).join(' and ')}; version 1.0.16 removed them, because they fail the intent and spec pull requests whose merge accepts them` : 'none' }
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
      process.stdout.write(`Warnings (${warnings.length}): ${warnings.map((c) => c.name).join(', ')}. Each WARN line names what it limits. These warnings do not change the exit code.\n`);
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

function cmdAccept(argv: string[]): number {
  if (refuseClaudeSession('accept')) return 2;
  const { flags, pos } = parseArgs(argv);
  const kind = pos[0];
  const second = (pos[1] || '').trim();
  if (kind === 'intent' || kind === 'spec') {
    process.stderr.write(`The product owner accepts ${kind}.md by merging its pull request, so accept takes only plan.\n`);
    const acTop = runCmd('git', ['rev-parse', '--show-toplevel'], path.resolve(typeof flags.dir === 'string' ? flags.dir : process.cwd()));
    for (const wf of RETIRED_WORKFLOWS) {
      if (acTop.ok && fs.existsSync(path.join(acTop.stdout, wf))) process.stderr.write(`${wf} is retired. A repository admin removes its required check from the branch ruleset first, then merges a pull request that deletes ${wf}.\n`);
    }
    return 1;
  }
  if (kind !== 'plan') {
    process.stderr.write('Usage: friday-sdlc accept plan [second-approver] [--no-push] [--dir <path>]\n');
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
  const branch = brRes.stdout;
  const slug = branch.replace(/\//g, '-');
  if (branch === 'main' || branch === 'master' || branch === 'trunk') {
    process.stderr.write(`Refused: switch to a <slug> change branch instead of "${branch}".\n`);
    return 1;
  }
  if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(slug)) {
    process.stderr.write(`Refused: the branch "${branch}" maps to the folder "${slug}", which is not a slug of lowercase words joined by single hyphens.\n`);
    return 1;
  }
  const hasOrigin = runCmd('git', ['remote', 'get-url', 'origin'], top).ok;
  if (!flags['no-push'] && hasOrigin) {
    const remoteExists = runCmd('git', ['ls-remote', '--exit-code', '--heads', 'origin', branch], top).ok;
    if (remoteExists) {
      const pullRes = runCmd('git', ['pull', '--ff-only', 'origin', branch], top);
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
  const header = 'docs(plan): accept plan';
  const commitRes = runCmd('git', ['commit', '-m', header, '--', rel], top);
  if (!commitRes.ok) {
    rollbackAccept();
    process.stderr.write(`${commitRes.stderr || commitRes.stdout}\n`);
    return 1;
  }
  if (!flags['no-push'] && hasOrigin) {
    const pushRes = runCmd('git', ['push', '-u', 'origin', branch], top);
    if (!pushRes.ok) {
      process.stderr.write(`${pushRes.stderr || pushRes.stdout}\n`);
      process.stderr.write(`The accept commit exists locally in ${top} but is not pushed.\n`);
      process.stderr.write(`Retry the push: git -C "${top}" push -u origin ${branch}\n`);
      process.stderr.write(`Undo the commit: git -C "${top}" reset --soft HEAD~1 && git -C "${top}" restore --staged -- ${rel}, then remove the Accepted by: line from ${rel}\n`);
      return 1;
    }
  }
  process.stdout.write(`Accepted ${rel} as ${approver} (${header}).\n`);
  return 0;
}

function cmdGrant(argv: string[]): number {
  const { flags, pos } = parseArgs(argv);
  const action = pos[0];
  if (action !== 'status' && refuseClaudeSession('grant')) return 2;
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
    '  update      [--dir <path>]',
    '  doctor      [--dir <path>] [--json]',
    '  accept      plan [second-approver] [--no-push] [--dir <path>]',
    '  grant       <ticket <id> [min] | release [sha] [min] | revoke [ticket|release] | status> [--dir <path>]',
    ''
  ].join('\n'));
  process.exit(0);
}

let rc = 1;
if (sub === 'init') rc = cmdInit(rest);
else if (sub === 'update') rc = cmdUpdate(rest);
else if (sub === 'doctor') rc = cmdDoctor(rest);
else if (sub === 'accept') rc = cmdAccept(rest);
else if (sub === 'grant') rc = cmdGrant(rest);
else {
  process.stderr.write(`Unknown command: ${sub}. Run \`friday-sdlc --help\`.\n`);
  rc = 1;
}
process.exit(rc);
