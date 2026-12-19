import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

interface GitResult {
  ok: boolean;
  out: string;
}

interface SecretScanResult {
  count: number;
  found: string;
}

interface GrantFile {
  change_ticket?: { id?: string; value?: string; branch?: string; expires?: number };
  release_approval?: { sha: string; expires?: number };
}

interface ProtectedMatch {
  kind: 'list' | 'plain' | 'ticket';
  glob: string;
  state?: 'missing' | 'format';
  re?: string;
}

interface ToolEdit {
  old_string?: string;
  new_string?: string;
  replace_all?: boolean;
}

interface ToolInput {
  file_path?: string;
  notebook_path?: string;
  target_notebook?: string;
  content?: string;
  new_source?: string;
  old_string?: string;
  new_string?: string;
  replace_all?: boolean;
  edits?: ToolEdit[];
  command?: string;
  cwd?: string;
}

interface HookPayload {
  tool_input?: ToolInput;
  command?: string;
  cwd?: string;
}

interface AppliedEdit {
  ok: boolean;
  text: string;
  added: string;
}

interface AcceptedPlan {
  sha: string;
  text: string;
}

const HERE = path.dirname(fileURLToPath(import.meta.url));
const HOOKS_ROOT = path.resolve(HERE, '..', '..');
const CONFIG_DIR = path.join(HOOKS_ROOT, 'config');
const TEMPLATES_DIR = path.join(HOOKS_ROOT, 'templates');

const ACCEPT_LINE_RE = /(?:accepted[ \t]+by[ \t]*:[ \t]*[^<\s.]|status\**[ \t]*:\**[ \t]*\**accepted\b)/i;
const DEFAULT_TICKET_RE = /^[A-Za-z]{2,}[A-Za-z0-9]*-?[0-9]+$/;

function blockWrite(target: string, problem: string, fix: string, retry?: string): number {
  const r = retry || 'Make the fix, then write the file again one time. When the same block repeats, stop and show this message to the person.';
  process.stderr.write(`The sdlc plugin hook blocked the write to ${target || 'this file'}.\nProblem: ${problem}\nFix: ${fix}\nRetry: ${r}\n`);
  return 2;
}

const RETRY_PERSON = 'Stop and show this message to the person. Finish every other step first. That person decides and runs this one action.';

function blockBash(cmd: string, problem: string, fix: string, retry?: string): number {
  const safeCmd = String(cmd || '').replace(/:\/\/[^/@ ]+@/g, '://***@');
  const r = retry || 'Make the fix yourself, then run the command again one time. Do not ask the person to run it. When the same block repeats, stop and show this message to the engineer.';
  process.stderr.write(`The sdlc plugin hook blocked this command: ${safeCmd}\nProblem: ${problem}\nFix: ${fix}\nRetry: ${r}\n`);
  return 2;
}

function readConfigLines(name: string): string[] {
  const p = path.join(CONFIG_DIR, name);
  if (!fs.existsSync(p)) return [];
  return fs.readFileSync(p, 'utf8').split(/\r?\n/).map((l) => l.trim()).filter((l) => l && !l.startsWith('#'));
}

function readPlaceholderRules(): { prefix: RegExp | null; exact: RegExp | null; accepted: RegExp | null } {
  const map: Record<string, string> = {};
  for (const line of readConfigLines('placeholders.txt')) {
    const idx = line.indexOf('=');
    if (idx > 0) map[line.slice(0, idx).trim()] = line.slice(idx + 1).trim();
  }
  const makeRe = (pat: string | undefined, wrap?: string): RegExp | null => {
    if (!pat) return null;
    try {
      return new RegExp(wrap ? wrap.replace('%s', pat) : pat, 'i');
    } catch {
      return null;
    }
  };
  return {
    prefix: makeRe(map.prefix, '^(?:%s)'),
    exact: makeRe(map.exact),
    accepted: makeRe(map.accepted, '^(?:%s)$')
  };
}

function isPlaceholderLine(line: string): boolean {
  let s = String(line || '').trim();
  s = s.replace(/^[-*+]\s+/, '').replace(/^\d+[.)]\s+/, '');
  s = s.replace(/^[A-Za-z][A-Za-z0-9 _-]{0,30}:\s*/, '');
  s = s.replace(/^[*_`~]+|[*_`~]+$/g, '').trim();
  if (!s) return true;
  if (/^<[^>]+>$/.test(s)) return true;
  const rules = readPlaceholderRules();
  if (rules.exact && rules.exact.test(s)) return true;
  if (rules.prefix && rules.prefix.test(s)) return true;
  return false;
}

function isSectionMissing(content: string): boolean {
  const lines = String(content || '').split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
  if (lines.length === 0) return true;
  return lines.every((l) => isPlaceholderLine(l));
}

function realpathNative(p: string): string {
  try {
    return toPosix(fs.realpathSync.native(p));
  } catch {
    try {
      return toPosix(fs.realpathSync(p));
    } catch {
      return toPosix(p);
    }
  }
}

function runGit(dir: string, args: string[]): GitResult {
  if (!dir) return { ok: false, out: '' };
  const res = spawnSync('git', ['-C', dir, ...args], { encoding: 'utf8', windowsHide: true, env: { ...process.env, GIT_TERMINAL_PROMPT: '0' } });
  return { ok: !res.error && res.status === 0, out: (res.stdout || '').trim() };
}

function toPosix(p: string): string {
  return String(p || '').replace(/\\/g, '/');
}

function existingDir(p: string): string | null {
  let cur = path.resolve(p);
  for (let i = 0; i < 64; i++) {
    if (fs.existsSync(cur)) {
      try {
        return fs.statSync(cur).isDirectory() ? cur : path.dirname(cur);
      } catch {
        return path.dirname(cur);
      }
    }
    const parent = path.dirname(cur);
    if (parent === cur) return null;
    cur = parent;
  }
  return null;
}

function canonicalPath(rawPath: string, baseDir: string): string {
  const normalized = toPosix(rawPath);
  const base = toPosix(baseDir || process.env.CLAUDE_PROJECT_DIR || process.cwd());
  const combined = (normalized.startsWith('/') || /^[A-Za-z]:\//.test(normalized))
    ? normalized
    : `${base.replace(/\/+$/, '')}/${normalized}`;
  const driveMatch = combined.match(/^([A-Za-z]:)(\/.*|$)/);
  let rootPrefix = driveMatch ? driveMatch[1] : '';
  const body = driveMatch ? driveMatch[2] : combined;
  const queue = body.split('/').filter((p) => p.length > 0);
  const stack: string[] = [];
  let hops = 0;
  while (queue.length > 0) {
    const part = queue.shift()!;
    if (part === '.') continue;
    if (part === '..') {
      stack.pop();
      continue;
    }
    const cand = `${rootPrefix}/${stack.length ? `${stack.join('/')}/` : ''}${part}`;
    let isLink = false;
    try {
      isLink = fs.lstatSync(cand).isSymbolicLink();
    } catch {
      isLink = false;
    }
    if (isLink && hops < 20) {
      try {
        const target = toPosix(fs.readlinkSync(cand));
        hops++;
        const tDrive = target.match(/^([A-Za-z]:)(\/.*|$)/);
        if (target.startsWith('/') || tDrive) {
          if (tDrive) rootPrefix = tDrive[1];
          stack.length = 0;
          const tParts = (tDrive ? tDrive[2] : target).split('/').filter((p) => p.length > 0);
          queue.unshift(...tParts);
        } else {
          const tParts = target.split('/').filter((p) => p.length > 0);
          queue.unshift(...tParts);
        }
        continue;
      } catch {}
    }
    stack.push(part);
  }
  const built = `${rootPrefix}/${stack.join('/')}`;
  const tail: string[] = [];
  let cur = built;
  while (!fs.existsSync(cur)) {
    const parent = path.posix.dirname(cur);
    if (parent === cur || parent === '.') break;
    tail.unshift(path.posix.basename(cur));
    cur = parent;
  }
  const real = fs.existsSync(cur) ? realpathNative(cur) : cur;
  return toPosix(tail.length ? `${real.replace(/\/+$/, '')}/${tail.join('/')}` : real);
}

function gitTop(dir: string): string | null {
  const r = runGit(dir, ['rev-parse', '--show-toplevel']);
  if (!r.ok || !r.out) return null;
  return realpathNative(r.out);
}

function gitDirOf(dir: string): string | null {
  const common = runGit(dir, ['rev-parse', '--git-common-dir']);
  if (common.ok && common.out) {
    return path.isAbsolute(common.out) ? common.out : path.resolve(dir, common.out);
  }
  const r = runGit(dir, ['rev-parse', '--git-dir']);
  if (!r.ok || !r.out) return null;
  return path.isAbsolute(r.out) ? r.out : path.resolve(dir, r.out);
}

function isCaseInsensitiveRepo(top: string): boolean {
  if (process.platform === 'win32' || process.platform === 'darwin') return true;
  return runGit(top, ['config', '--bool', 'core.ignorecase']).out === 'true';
}

function repoRelative(top: string, canon: string): string | null {
  const fold = isCaseInsensitiveRepo(top);
  const topCmp = fold ? top.toLowerCase() : top;
  const pCmp = fold ? canon.toLowerCase() : canon;
  const prefix = topCmp.endsWith('/') ? topCmp : `${topCmp}/`;
  if (!pCmp.startsWith(prefix)) return null;
  return canon.slice(prefix.length);
}

function isSdlcRepo(top: string | null): boolean {
  if (!top) return false;
  return (
    fs.existsSync(path.join(top, 'sdlc.yml')) ||
    fs.existsSync(path.join(top, 'intent')) ||
    fs.existsSync(path.join(top, 'incidents')) ||
    fs.existsSync(path.join(top, '.claude', 'protected-paths'))
  );
}

function scanSecrets(text: string): SecretScanResult {
  const lit: Array<[string, RegExp]> = [
    ['an AWS access key', /(AKIA|ASIA)[0-9A-Z]{16}/g],
    ['a private key', /-----BEGIN [A-Z ]*PRIVATE KEY/g],
    ['a GitHub token', /(gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{40,})/g],
    ['a GitLab token', /glpat-[A-Za-z0-9_-]{20,}/g],
    ['a Slack token', /(xox[abprs]-[A-Za-z0-9-]{10,}|xapp-[0-9]+-[A-Za-z0-9-]{10,}|hooks\.slack\.com\/services\/T[A-Z0-9]+\/B[A-Z0-9]+\/[A-Za-z0-9]+)/g],
    ['a Stripe key', /(sk|rk)_(live|test)_[A-Za-z0-9]{16,}/g],
    ['an npm token', /npm_[A-Za-z0-9]{36}/g],
    ['a Google API key', /AIza[0-9A-Za-z_-]{35}/g],
    ['a JSON web token', /eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}/g]
  ];
  const val: Array<[string, RegExp, boolean]> = [
    ['an API secret key', /(?:^|[^A-Za-z0-9_.-])(sk-[A-Za-z0-9_-]{32,})/gi, false],
    ['a bearer token', /bearer[\t ]+([A-Za-z0-9._~+/=-]{16,})/gi, false],
    ['a password in a URL', /[a-z][a-z0-9+.-]*:\/\/[^/:@ ]+:([^/@ $<{]+)@/gi, false],
    ['a password value', /[a-z0-9_-]*(?:password|passwd|pass(?![a-z])|pwd(?![a-z])|secret|api[_-]?key|token)[a-z0-9_-]*["']?[\t ]*(?::[\t ]*[a-z_][a-z0-9_.[\]]*[\t ]*)?[:=][\t ]*["']?([^"'$<{ #,;)]{8,})/gi, true],
    ['a hardcoded fallback', /(?:password|passwd|secret|api[_-]?key|token)[^|\n]*\|\|[\t ]*["']([^"']{8,})/gi, true]
  ];
  const lines = String(text || '').split(/\r?\n/);
  let count = 0;
  const litLines: number[][] = lit.map(() => []);
  const valLines: number[][] = val.map(() => []);
  for (let idx = 0; idx < lines.length; idx++) {
    const ln = idx + 1;
    const line = lines[idx]
      .replace(/AKIAIOSFODNN7EXAMPLE/g, '')
      .replace(/wJalrXUtnFEMI\/K7MDENG\/bPxRfiCYEXAMPLEKEY/g, '');
    for (let i = 0; i < lit.length; i++) {
      const re = lit[i][1];
      re.lastIndex = 0;
      let hits = 0;
      while (re.exec(line)) hits++;
      if (hits > 0) {
        count += hits;
        litLines[i].push(ln);
      }
    }
    for (let i = 0; i < val.length; i++) {
      const [, re, checkName] = val[i];
      re.lastIndex = 0;
      let seen = false;
      let m: RegExpExecArray | null;
      while ((m = re.exec(line))) {
        const v = m[1] || '';
        if (checkName) {
          const nm = (m[0].match(/^[^A-Za-z]*([A-Za-z0-9_-]*)/) || [])[1] || '';
          if (/(hash|regex|pattern|name|arn|type|field|label|path|file|env|var|id|url|header|prefix)$/i.test(nm)) continue;
          if (/^(test|fake|dummy|example|sample|mock|changeme|placeholder)/i.test(v)) continue;
          if (/^[a-z][a-z0-9]*(_[a-z0-9]+)+$/.test(v)) continue;
        }
        if (/[A-Za-z]/.test(v) && /[0-9]/.test(v)) {
          count++;
          if (!seen) {
            valLines[i].push(ln);
            seen = true;
          }
        }
      }
    }
  }
  const parts: string[] = [];
  for (let i = 0; i < lit.length; i++) {
    if (litLines[i].length) parts.push(`${lit[i][0]} on line ${litLines[i].join(' ')}`);
  }
  for (let i = 0; i < val.length; i++) {
    if (valLines[i].length) parts.push(`${val[i][0]} on line ${valLines[i].join(' ')}`);
  }
  return { count, found: parts.join(', ') };
}

function globToRegex(glob: string): RegExp {
  let g = glob.replace(/^\/+/, '').replace(/^\.\//, '');
  if (g.endsWith('/')) g += '*';
  let out = '^';
  for (let i = 0; i < g.length; i++) {
    if (g[i] === '*' && g[i + 1] === '*') {
      if (g[i + 2] === '/') {
        out += '(?:.*/)?';
        i += 2;
      } else {
        out += '.*';
        i += 1;
      }
    } else if (g[i] === '*') {
      out += '.*';
    } else if (g[i] === '?') {
      out += '.';
    } else {
      out += g[i].replace(/[.+^${}()|[\]\\]/g, '\\$&');
    }
  }
  return new RegExp(`${out}$`, 'i');
}

function readGrant(top: string): GrantFile | null {
  const gd = gitDirOf(top);
  if (!gd) return null;
  const gp = path.join(gd, 'sdlc-grant.json');
  if (!fs.existsSync(gp)) return null;
  try {
    return JSON.parse(fs.readFileSync(gp, 'utf8')) as GrantFile;
  } catch {
    return null;
  }
}

function activeGrantTicket(top: string): string {
  const g = readGrant(top);
  if (!g || !g.change_ticket) return '';
  const now = Math.floor(Date.now() / 1000);
  const br = runGit(top, ['symbolic-ref', '--short', 'HEAD']).out;
  if ((g.change_ticket.expires || 0) < now) return '';
  if (g.change_ticket.branch && g.change_ticket.branch !== br) return '';
  return String(g.change_ticket.id || g.change_ticket.value || '').trim();
}

function activeGrantRelease(top: string): string {
  const g = readGrant(top);
  if (!g || !g.release_approval) return '';
  const now = Math.floor(Date.now() / 1000);
  if ((g.release_approval.expires || 0) < now) return '';
  return String(g.release_approval.sha || '').trim().toLowerCase();
}

function checkProtected(top: string, rel: string): ProtectedMatch | null {
  const normRel = toPosix(rel).replace(/^\/+/, '');
  if (normRel.toLowerCase() === '.claude/protected-paths') {
    return { kind: 'list', glob: '.claude/protected-paths' };
  }
  const pf = path.join(top, '.claude', 'protected-paths');
  if (!fs.existsSync(pf)) return null;
  const lines = fs.readFileSync(pf, 'utf8').split(/\r?\n/);
  const ticketVal = (process.env.CHANGE_TICKET || '').trim() || activeGrantTicket(top);
  let ticketFail: ProtectedMatch | null = null;
  for (const raw of lines) {
    const stripped = raw.replace(/\s+#.*$/, '').trim();
    if (!stripped || stripped.startsWith('#')) continue;
    const parts = stripped.split(/\s+/);
    const glob = parts[0];
    const mode = (parts[1] || '').toLowerCase();
    const customRe = parts[2] || '';
    if (!globToRegex(glob).test(normRel)) continue;
    if (mode !== 'ticket') {
      return { kind: 'plain', glob };
    }
    let re: RegExp | null = DEFAULT_TICKET_RE;
    if (customRe) {
      try {
        re = new RegExp(`^(?:${customRe})$`);
      } catch {
        re = null;
      }
    }
    if (!ticketVal) {
      ticketFail = { kind: 'ticket', glob, state: 'missing', re: customRe || '^[A-Za-z]{2,}[A-Za-z0-9]*-?[0-9]+$' };
    } else if (!re || !re.test(ticketVal)) {
      ticketFail = { kind: 'ticket', glob, state: 'format', re: customRe || '^[A-Za-z]{2,}[A-Za-z0-9]*-?[0-9]+$' };
    }
  }
  return ticketFail;
}

function caseGlob(pattern: string): RegExp {
  const body = pattern.replace(/[.+^${}()|\\]/g, '\\$&').replace(/\*/g, '.*').replace(/\?/g, '.');
  return new RegExp(`^${body}$`);
}

function isTestPath(rel: string): boolean {
  const p = toPosix(rel);
  const name = path.posix.basename(p);
  const low = `/${p.toLowerCase()}`;
  let skip = false;
  for (const line of readConfigLines('test-patterns.txt')) {
    const idx = line.indexOf('=');
    if (idx <= 0) continue;
    const kind = line.slice(0, idx);
    const re = caseGlob(line.slice(idx + 1));
    if (kind === 'exclude' && re.test(name)) skip = true;
    if (kind === 'name' && !skip && re.test(name)) return true;
    if (kind === 'path' && re.test(low)) return true;
  }
  return false;
}

function isPlaceholderName(name: string): boolean {
  const n = String(name || '').trim().toLowerCase();
  if (!n) return true;
  if (/^<.*>$/.test(n)) return true;
  const rules = readPlaceholderRules();
  if (rules.accepted && rules.accepted.test(n)) return true;
  if (rules.exact && rules.exact.test(n)) return true;
  if (rules.prefix && rules.prefix.test(n)) return true;
  return false;
}

function defaultRef(top: string): string {
  for (const ref of ['refs/remotes/origin/HEAD', 'refs/remotes/origin/main', 'refs/remotes/origin/master', 'refs/heads/main', 'refs/heads/master']) {
    if (runGit(top, ['rev-parse', '--verify', '-q', `${ref}^{commit}`]).ok) return ref;
  }
  return '';
}

function mergedGate(top: string, sibRel: string, name: string, cmd: string): string[] | null {
  if (!top) return null;
  const ref = defaultRef(top);
  if (!ref) return ['The repository has no default branch, so the hook cannot see whether the product owner merged ' + name + '.', 'Push the default branch, or run `git fetch origin`.'];
  if (runGit(top, ['cat-file', '-e', `${ref}:${sibRel}`]).ok) return null;
  return [`${sibRel} is not on the default branch (${ref.replace(/^refs\//, '')}). A merge of its pull request by the product owner accepts ${name}.`, `Wait for the product owner to merge the pull request of ${name} from ${cmd}. Then run \`git fetch origin\` and start this file on a branch from the default branch.`];
}

function acceptedPlanCommit(top: string, slug: string): AcceptedPlan | null {
  const rel = `intent/${slug}/plan.md`;
  const r = runGit(top, ['log', '-1', '--format=%H', '-G', '^Accepted by:', '--', rel]);
  if (!r.ok || !r.out) return null;
  const sha = r.out.split(/\r?\n/)[0].trim();
  const content = runGit(top, ['show', `${sha}:${rel}`]);
  if (!content.ok) return null;
  const m = content.out.match(/^Accepted by:[ \t]*([^\r\n.]+)/m);
  if (!m) return null;
  const who = m[1].replace(/\s+on\s+.*$/i, '').trim();
  if (isPlaceholderName(who)) return null;
  return { sha, text: content.out };
}

function planLists(planText: string, want: string): boolean {
  let on = false;
  for (const line of String(planText || '').split(/\r?\n/)) {
    if (/^##\s+/.test(line)) {
      on = /^##\s+files that change\s*$/i.test(line);
      continue;
    }
    if (!on) continue;
    let from = 0;
    for (let i = line.indexOf(want, from); i >= 0; i = line.indexOf(want, from)) {
      const before = i === 0 ? '' : line[i - 1];
      let after = line[i + want.length] || '';
      if (after === '.') after = line[i + want.length + 1] || '';
      if (!/[A-Za-z0-9_.\/-]/.test(before) && !/[A-Za-z0-9_\/-]/.test(after)) return true;
      from = i + 1;
    }
  }
  return false;
}

function extractPlanFiles(planText: string): string[] {
  const lines = String(planText || '').split(/\r?\n/);
  let inSec = false;
  const files: string[] = [];
  for (const line of lines) {
    if (/^##\s+/.test(line)) {
      inSec = /^##\s+Files that change\s*$/i.test(line);
      continue;
    }
    if (!inSec) continue;
    const stripped = line.replace(/^\s*(?:[-*+]|\d+\.)\s+/, '');
    if (stripped === line) continue;
    let foundBacktick = false;
    for (const m of stripped.matchAll(/`([^`\s]+)`/g)) {
      const cleaned = toPosix(m[1]).replace(/^\.\//, '').replace(/^\/+/, '').replace(/[,:;.)]+$/, '');
      if (cleaned) {
        files.push(cleaned);
        foundBacktick = true;
      }
    }
    if (!foundBacktick) {
      const first = stripped.match(/^([^\s`]+)/);
      if (first) {
        const rawTok = first[1];
        if (!/^\*\*|^__|^\*[^/]/.test(rawTok)) {
          const cleaned = toPosix(rawTok).replace(/^\.\//, '').replace(/^\/+/, '').replace(/[,:;.)]+$/, '');
          if (cleaned && cleaned !== '*' && cleaned !== '**') files.push(cleaned);
        }
      }
    }
  }
  return [...new Set(files)];
}

function hasLiveSubstitution(cmd: string): boolean {
  let quote = '';
  for (let i = 0; i < cmd.length; i++) {
    const c = cmd[i];
    if (quote === "'") {
      if (c === "'") quote = '';
      continue;
    }
    if (c === '\\') {
      i++;
      continue;
    }
    if (c === '$' || c === '`') return true;
    if (quote === '"') {
      if (c === '"') quote = '';
      continue;
    }
    if (c === "'" || c === '"') quote = c;
  }
  return false;
}

function testChangeAllowed(top: string, slug: string, rel: string): boolean {
  const acc = acceptedPlanCommit(top, slug);
  if (!acc) return false;
  const norm = toPosix(rel).replace(/^\.\//, '');
  if (!planLists(acc.text, norm)) return false;
  const later = runGit(top, ['log', `${acc.sha}..HEAD`, '--format=%s', '--', norm]);
  return later.ok && !later.out.split(/\r?\n/).some((subject) => /^test(\(|:)/.test(subject));
}

function applyToolEdits(toolInput: ToolInput, targetPath: string): AppliedEdit {
  if (typeof toolInput.content === 'string') {
    return { ok: true, text: toolInput.content, added: toolInput.content };
  }
  if (typeof toolInput.new_source === 'string') {
    return { ok: true, text: toolInput.new_source, added: toolInput.new_source };
  }
  const edits: ToolEdit[] = Array.isArray(toolInput.edits)
    ? toolInput.edits
    : [{ old_string: toolInput.old_string || '', new_string: toolInput.new_string || '', replace_all: Boolean(toolInput.replace_all) }];
  let text = fs.existsSync(targetPath) ? fs.readFileSync(targetPath, 'utf8') : '';
  const addedParts: string[] = [];
  for (const e of edits) {
    const o = String(e.old_string || '');
    const n = String(e.new_string || '');
    addedParts.push(n);
    if (!o) {
      if (!text) text = n;
      continue;
    }
    if (!text.includes(o)) return { ok: false, text, added: addedParts.join('\n') };
    text = e.replace_all ? text.split(o).join(n) : text.replace(o, () => n);
  }
  return { ok: true, text, added: addedParts.join('\n') };
}

function fenceLine(state: { mark: string }, line: string): boolean {
  const m = /^ {0,3}(`{3,}|~{3,})(.*)$/.exec(line);
  if (!m) return false;
  if (!state.mark) {
    if (m[1][0] === '`' && m[2].includes('`')) return false;
    state.mark = m[1];
    return true;
  }
  if (m[1][0] === state.mark[0] && m[1].length >= state.mark.length && /^\s*$/.test(m[2])) {
    state.mark = '';
    return true;
  }
  return false;
}

function sectionContent(text: string, heading: string): string {
  const lines = String(text || '').split(/\r?\n/);
  let inSec = false;
  const out: string[] = [];
  const fence = { mark: '' };
  for (const line of lines) {
    if (!fenceLine(fence, line) && !fence.mark && /^##\s+/.test(line)) {
      inSec = line.trim().toLowerCase() === `## ${heading.toLowerCase()}`;
      continue;
    }
    if (inSec && line.trim()) out.push(line.trim());
  }
  return out.join('\n');
}

function emitUpdatedInput(toolInput: ToolInput, pathKey: string, givenPath: string, fixedText: string, targetPath: string): void {
  let updatedInput: Record<string, unknown>;
  if (typeof toolInput.content === 'string') {
    updatedInput = { [pathKey]: givenPath, content: fixedText };
  } else if (typeof toolInput.new_source === 'string') {
    updatedInput = { [pathKey]: givenPath, new_source: fixedText };
  } else if (Array.isArray(toolInput.edits)) {
    const oldText = fs.existsSync(targetPath) ? fs.readFileSync(targetPath, 'utf8') : '';
    updatedInput = { [pathKey]: givenPath, edits: [{ old_string: oldText, new_string: fixedText }] };
  } else {
    const oldText = fs.existsSync(targetPath) ? fs.readFileSync(targetPath, 'utf8') : '';
    updatedInput = { [pathKey]: givenPath, old_string: oldText, new_string: fixedText, replace_all: false };
  }
  process.stdout.write(`${JSON.stringify({ hookSpecificOutput: { hookEventName: 'PreToolUse', permissionDecision: 'allow', updatedInput } })}\n`);
}

export function runWrite(raw: string): number {
  if (!raw || !raw.trim()) {
    return blockWrite('', 'The hook received no input from the editor.', 'Write the file again. When the same block repeats, show this message to the plugin maintainer.');
  }
  let payload: HookPayload;
  try {
    payload = JSON.parse(raw) as HookPayload;
  } catch {
    return blockWrite('', 'The hook received input that is not JSON.', 'Write the file again. When the same block repeats, show this message to the plugin maintainer.');
  }
  const ti: ToolInput = payload.tool_input || {};
  const pathKey: 'file_path' | 'notebook_path' | 'target_notebook' = ti.file_path != null ? 'file_path' : (ti.notebook_path != null ? 'notebook_path' : 'target_notebook');
  const givenPath = ti[pathKey] || '';
  if (!givenPath) return 0;
  const baseDir = payload.cwd || ti.cwd || process.env.CLAUDE_PROJECT_DIR || process.cwd();
  const canon = canonicalPath(givenPath, baseDir);
  const lbase = path.posix.basename(canon).toLowerCase();

  const applied = applyToolEdits(ti, canon);
  if (applied.added) {
    const scanAdd = scanSecrets(applied.added);
    if (scanAdd.found) {
      return blockWrite(canon, `The content holds a credential: ${scanAdd.found}.`, 'Remove the value. Read it from an environment variable or a secret store instead, for example `process.env.DB_PASSWORD`.', 'Make the fix, then write the file again one time. Never paste the value in the chat.');
    }
  }
  if (!applied.ok) {
    return blockWrite(canon, 'The hook could not apply this edit, so it cannot check the file it leaves.', 'Write the whole file with the Write tool instead.');
  }
  if (typeof ti.content !== 'string' && typeof ti.new_source !== 'string' && fs.existsSync(canon)) {
    const oldText = fs.readFileSync(canon, 'utf8');
    const oldLines = new Set(oldText.split(/\r?\n/));
    const addedLines = scanSecrets(applied.text.split(/\r?\n/).filter((l) => !oldLines.has(l)).join('\n'));
    if (addedLines.found) {
      return blockWrite(canon, `The file this edit leaves holds a new credential: ${addedLines.found}.`, 'Remove the value. Read it from an environment variable or a secret store instead, for example `process.env.DB_PASSWORD`.', 'Make the fix, then write the file again one time. Never paste the value in the chat.');
    }
    const before = scanSecrets(oldText).count;
    const after = scanSecrets(applied.text);
    if (after.found && after.count > before) {
      return blockWrite(canon, `The file this edit leaves holds a new credential: ${after.found}.`, 'Remove the value. Read it from an environment variable or a secret store instead, for example `process.env.DB_PASSWORD`.', 'Make the fix, then write the file again one time. Never paste the value in the chat.');
    }
  }

  const lowerCanon = `/${canon.toLowerCase()}`;
  if (/\/\.git(\/|$)/.test(lowerCanon)) {
    return blockWrite(canon, `${canon} is inside the git folder, and an agent does not edit git's config or hooks.`, 'Change git settings with git commands so the hooks can check them. Ask the engineer for any other change.', 'Stop now. Show this message to the engineer.');
  }
  if (/\/\.githooks(\/|$)/.test(lowerCanon)) {
    return blockWrite(canon, `${canon} holds repository git hooks, and a change there can weaken or switch off hook gates.`, 'Ask the engineer to change repository git hooks.', 'Stop now. Show this message to the engineer.');
  }
  if (/\/\.husky(\/|$)/.test(lowerCanon)) {
    return blockWrite(canon, `${canon} holds husky git hooks, and a change there can weaken or switch off hook gates.`, 'Ask the engineer to change husky hooks.', 'Stop now. Show this message to the engineer.');
  }
  if (/\/hooks\/hooks\.json$/.test(lowerCanon)) {
    return blockWrite(canon, `${canon} registers plugin hooks, and a change there can weaken or switch off hook gates.`, 'Ask the engineer to change hook registrations.', 'Stop now. Show this message to the engineer.');
  }
  if (/\/\.claude\/settings(\.local)?\.json$/.test(lowerCanon)) {
    return blockWrite(canon, `${canon} holds the hook settings, and a change there can switch these hooks off.`, 'Ask the engineer to change the hook settings.', 'Stop now. Show this message to the engineer.');
  }
  if (/\/\.claude\/hooks(\/|$)/.test(lowerCanon)) {
    return blockWrite(canon, `${canon} holds repository hook scripts, and a change there can weaken or switch off hook gates.`, 'Ask the engineer to change repository hooks.', 'Stop now. Show this message to the engineer.');
  }

  const ed = existingDir(canon);
  const top = ed ? gitTop(ed) : null;
  const rel = top ? repoRelative(top, canon) : null;

  if ((process.env.SDLC_HOOK_SCOPE || 'all') === 'repo') {
    if (!rel || (rel.toLowerCase() !== '.claude/protected-paths' && !isSdlcRepo(top))) {
      return 0;
    }
  }

  if (top && rel) {
    const prot = checkProtected(top, rel);
    if (prot) {
      if (prot.kind === 'list') {
        return blockWrite(canon, '.claude/protected-paths is the list of protected paths.', 'Ask the code owner to edit this file. The agent does not edit it.', 'Stop now. Show this message to the engineer.');
      }
      if (prot.kind === 'ticket') {
        const msg = prot.state === 'format'
          ? `${rel} matches the line \`${prot.glob} ticket\` in .claude/protected-paths. An edit to this path needs a change ticket, and CHANGE_TICKET does not match the pattern \`${prot.re}\`.`
          : `${rel} matches the line \`${prot.glob} ticket\` in .claude/protected-paths. An edit to this path needs a change ticket, and CHANGE_TICKET is not set.`;
        return blockWrite(canon, msg, 'Ask the change manager for a ticket. The engineer exports CHANGE_TICKET=<ticket id> in a shell, then restarts the editor from that shell.', 'Stop now. Do not edit this path until the engineer confirms the ticket.');
      }
      return blockWrite(canon, `${rel} matches the line \`${prot.glob}\` in .claude/protected-paths.`, 'Change the source it is generated from, or ask the code owner. Leave this path unchanged.', 'Stop now. Show this message to the engineer.');
    }

    const branchRes = runGit(top, ['symbolic-ref', '--short', 'HEAD']);
    const branch = branchRes.ok ? branchRes.out : '';
    const hasIntentDir = fs.existsSync(path.join(top, 'intent'));
    const hasIncDir = fs.existsSync(path.join(top, 'incidents'));

    if (!branch && hasIntentDir && !/^intent\/[^/]+\.md$/i.test(rel)) {
      return blockWrite(canon, 'HEAD is detached in a repository with intent/ folders, so the hook cannot tell whether the plan is accepted.', 'Run `git switch -c <slug>` with a flat name, or switch to the branch of the change, then write the file.');
    }

    if (/^intent\/[^/]+\/[^/]+\/.+$/i.test(rel) && !/^intent\/[^/]+\/evidence\//i.test(rel)) {
      return blockWrite(canon, `Files under intent/ must live in one flat folder intent/<slug>/, not nested under ${rel}.`, 'Use a flat branch and folder name such as `git branch -m <slug>` and write under `intent/<slug>/`.', 'Stop now. Show this message to the engineer.');
    }

    if (/^intent\/[^/]+\/(intent|spec|plan)\.md$/i.test(rel) && applied.ok) {
      const oldLines = new Set(fs.existsSync(canon) ? fs.readFileSync(canon, 'utf8').split(/\r?\n/) : []);
      const newLines = applied.text.split(/\r?\n/);
      for (const l of newLines) {
        if (ACCEPT_LINE_RE.test(l) && !oldLines.has(l)) {
          return blockWrite(canon, `The edit adds an acceptance line to ${lbase}. A person writes that line, not an agent.`, 'Remove the acceptance line from this edit. Ask the person to write it and commit it outside this command.', 'Stop now. Tell the person that the acceptance line is theirs to write.');
        }
      }
      const slug = rel.split('/')[1];
      if (branch !== slug) {
        return blockWrite(canon, `Files under intent/${slug}/ live on the branch ${slug}. The current branch is ${branch || 'a detached HEAD'}.`, `Run \`git switch -c ${slug}\` or \`git switch ${slug}\`. Keep the folder name and the branch name the same.`);
      }
    }

    const changeDir = branch ? `intent/${branch}` : '';
    const inChange = Boolean(branch && (fs.existsSync(path.join(top, changeDir)) || runGit(top, ['cat-file', '-e', `HEAD:${changeDir}`]).ok));
    const inIncident = Boolean(branch && runGit(top, ['cat-file', '-e', `HEAD:incidents/${branch}.md`]).ok);
    let pendingDriftMsg = '';

    if (!inChange) {
      if ((hasIntentDir || hasIncDir) && !inIncident) {
        const allowedRoot = /^(intent\/|incidents\/|sdlc\.yml$|CLAUDE\.md$|AGENTS\.md$|REVIEW\.md$|bands\.yaml$|\.claude\/rules\/sdlc\/|\.claude\/skills\/|\.claude\/agents\/|evals\/|\.github\/workflows\/agent-evals\.yml$)/i;
        const setupFile = branch === 'sdlc-install' && /^\.github\/(CODEOWNERS|PULL_REQUEST_TEMPLATE\.md)$/.test(rel);
        if (!allowedRoot.test(rel) && !setupFile) {
          if (branch && fs.existsSync(path.join(top, `incidents/${branch}.md`))) {
            return blockWrite(canon, `incidents/${branch}.md exists on disk but is not committed in HEAD yet, so code waits for the incident commit.`, `Commit incidents/${branch}.md first with \`git add incidents/${branch}.md && git commit -m "docs(incident): add lessons"\`.`, 'Stop now. Tell the engineer to commit the incident file.');
          }
          return blockWrite(canon, `The branch ${branch} has no intent/${branch} folder, so code waits for an intent.`, 'A branch name holds no slash, so run `git switch -c <slug>` first when this one does. Run /sdlc:intent on the branch. An incident fix has incidents/<branch>.md instead.', 'Stop. Give the person the one command /sdlc:intent, which asks them the intent questions.');
        }
      }
    } else {
      const inChangeMd = rel.startsWith(`${changeDir}/`) && rel.toLowerCase().endsWith('.md');
      if (!inChangeMd && rel.toLowerCase() !== 'bands.yaml') {
        const acc = acceptedPlanCommit(top, branch);
        if (!acc) {
          return blockWrite(canon, `${changeDir} has no accepted plan, so code waits for the plan. ${changeDir}/plan.md has no committed Accepted by line.`, 'Run /sdlc:plan. The engineer accepts the plan, and the engineer commits the Accepted by line.', 'Stop now. Tell the person that the change waits for an accepted plan.');
        }
        const skipDriftNames = new Set(['intent.md', 'spec.md', 'plan.md', 'claude.md', 'agents.md', 'skill.md', 'verifier.md', 'review.md', 'agent-evals.yml', 'bands.yaml']);
        if (!skipDriftNames.has(lbase) && !/(^|\/)incidents\/[^/]+\.md$/i.test(rel) && !rel.startsWith(`${changeDir}/evidence/`)) {
          const wtPlanPath = path.join(top, changeDir, 'plan.md');
          const normRel = toPosix(rel).replace(/^\.\//, '');
          const inPlan = planLists(acc.text, normRel) || (fs.existsSync(wtPlanPath) && planLists(fs.readFileSync(wtPlanPath, 'utf8'), normRel));
          if (!inPlan) {
            pendingDriftMsg = `Scope drift notice: ${rel} is not listed under ## Files that change in ${changeDir}/plan.md. Confirm with the engineer and add ${rel} to ${changeDir}/plan.md before committing, or keep edits within the listed files.`;
          }
        }
      }
    }

    if (isTestPath(rel) && runGit(top, ['cat-file', '-e', `HEAD:${rel}`]).ok) {
      if (!branch && (hasIntentDir || hasIncDir)) {
        return blockWrite(canon, `${rel} is a committed test, and HEAD is detached, so the hook cannot find the accepted plan.`, 'Switch to the branch <slug>. Fix the code, not the test.');
      }
      if (!inChange && inIncident) {
        return blockWrite(canon, `${rel} is a committed test, and the branch ${branch} fixes the incident in incidents/${branch}.md.`, 'Fix the code, not the test. When the test itself is wrong, stop and ask the incident commander.', 'Do not edit this test. Fix the code yourself. When the test itself is wrong, stop and ask the incident commander.');
      }
      if (inChange && !testChangeAllowed(top, branch, rel)) {
        return blockWrite(canon, `${rel} is a committed test. The accepted intent/${branch}/plan.md does not list it, or a test(...) commit holds it since the engineer accepted the plan.`, 'Fix the code, not the test. When the test itself is wrong, stop and ask the engineer. The engineer adds the test under Files that change and accepts the plan again.', 'Do not edit this test. Fix the code yourself. When the test itself is wrong, stop and ask the engineer.');
      }
    }
    if (pendingDriftMsg) {
      process.stdout.write(`${JSON.stringify({ hookSpecificOutput: { hookEventName: 'PreToolUse', permissionDecision: 'allow', additionalContext: pendingDriftMsg } })}\n`);
    }
  }

  const readCommittedSibling = (sibName: string): { exists: boolean; committed: boolean; text: string } => {
    const sibPath = path.join(path.dirname(canon), sibName);
    const hasHead = Boolean(top && runGit(top, ['rev-parse', '--verify', 'HEAD']).ok);
    if (top && rel && hasHead) {
      const sibRel = `${path.posix.dirname(rel)}/${sibName}`;
      const committed = runGit(top, ['show', `HEAD:${sibRel}`]);
      if (committed.ok) return { exists: true, committed: true, text: committed.out };
      return { exists: fs.existsSync(sibPath), committed: false, text: '' };
    }
    if (fs.existsSync(sibPath)) return { exists: true, committed: true, text: fs.readFileSync(sibPath, 'utf8') };
    return { exists: false, committed: false, text: '' };
  };

  if (lbase === 'intent.md' && /\/intent\/[^/]+\/intent\.md$/i.test(canon)) {
    const missing = ['Problem', 'Proposed outcome', 'Affected users and systems', 'Constraints'].filter((h) => isSectionMissing(sectionContent(applied.text, h)));
    if (missing.length) {
      return blockWrite(canon, `These sections have no answer: ${missing.join(', ')}.`, 'Write the answer from the chat under each empty heading.');
    }
  }
  if (lbase === 'spec.md' && /\/intent\/[^/]+\/spec\.md$/i.test(canon)) {
    const sib = readCommittedSibling('intent.md');
    if (!sib.exists) {
      return blockWrite(canon, 'intent.md does not exist next to this file.', 'Run /sdlc:intent first. This command starts after the product owner accepts intent.md.');
    }
    const gate = top && rel ? mergedGate(top, `${path.posix.dirname(rel)}/intent.md`, 'intent.md', '/sdlc:intent') : null;
    if (gate) return blockWrite(canon, gate[0], gate[1]);
    const missing = ['Requirements', 'Design', 'How each constraint in the intent is met'].filter((h) => isSectionMissing(sectionContent(applied.text, h)));
    if (missing.length) {
      return blockWrite(canon, `These sections have no answer: ${missing.join(', ')}.`, 'Write the answer under each empty heading.');
    }
  }
  if (lbase === 'plan.md' && /\/intent\/[^/]+\/plan\.md$/i.test(canon)) {
    const specSib = readCommittedSibling('spec.md');
    const intentSib = readCommittedSibling('intent.md');
    const planDir = rel ? path.posix.dirname(rel) : '';
    let gateSib = specSib.exists ? { name: 'spec.md', rel: `${planDir}/spec.md`, cmd: '/sdlc:spec', sib: specSib } : { name: 'intent.md', rel: `${planDir}/intent.md`, cmd: '/sdlc:intent', sib: intentSib };
    if (!gateSib.sib.exists && top && rel) {
      const slug = path.posix.basename(path.posix.dirname(rel));
      const dash = slug.lastIndexOf('-');
      if (dash > 0) {
        const parentSlug = slug.slice(0, dash);
        const pSpec = runGit(top, ['show', `HEAD:intent/${parentSlug}/spec.md`]);
        const pIntent = runGit(top, ['show', `HEAD:intent/${parentSlug}/intent.md`]);
        if (pSpec.ok) gateSib = { name: `intent/${parentSlug}/spec.md`, rel: `intent/${parentSlug}/spec.md`, cmd: '/sdlc:spec', sib: { exists: true, committed: true, text: pSpec.out } };
        else if (pIntent.ok) gateSib = { name: `intent/${parentSlug}/intent.md`, rel: `intent/${parentSlug}/intent.md`, cmd: '/sdlc:intent', sib: { exists: true, committed: true, text: pIntent.out } };
      }
    }
    if (!gateSib.sib.exists) {
      return blockWrite(canon, 'Neither spec.md nor intent.md exists next to this plan.', 'Run /sdlc:intent (and /sdlc:spec when needed) first, and wait for acceptance before writing plan.md.');
    }
    const planGate = top && rel ? mergedGate(top, gateSib.rel, gateSib.name, gateSib.cmd) : null;
    if (planGate) return blockWrite(canon, planGate[0], planGate[1]);
    const missing = ['Files that change', 'Order of work', 'Proof', 'Risks'].filter((h) => isSectionMissing(sectionContent(applied.text, h)));
    if (missing.length) {
      return blockWrite(canon, `These sections have no answer: ${missing.join(', ')}.`, 'Write the answer under each empty heading.');
    }
    if (!/^\s*1[.)]\s+\S/m.test(sectionContent(applied.text, 'Order of work'))) {
      return blockWrite(canon, 'Order of work has no numbered step.', 'List the implementation steps starting with `1.`.');
    }
    const proofText = sectionContent(applied.text, 'Proof');
    if (!/command\s*:/i.test(proofText) && !/`[^`]+`/.test(proofText)) {
      return blockWrite(canon, 'Proof has no checkable command.', 'Add `Command:` and `Pass shows:` entries under `## Proof`.');
    }
  }
  if (lbase === 'bands.yaml' && (!top || (rel && rel.toLowerCase() === 'bands.yaml'))) {
    if (!/^\s*metric\s*:\s*\S/m.test(applied.text) || !/^\s*baseline\s*:\s*\S/m.test(applied.text)) {
      return blockWrite(canon, 'bands.yaml must declare metric and baseline.', 'Ask the service owner to add metric, baseline, and tiers in bands.yaml.');
    }
    const bLines = applied.text.split(/\r?\n/);
    let in2s = false;
    let ind2s = 0;
    let inTools = false;
    let indTools = 0;
    const twoTools: string[] = [];
    for (const rawLine of bLines) {
      const clean = rawLine.replace(/(^|\s)#.*$/, '');
      if (!clean.trim()) continue;
      const ind = clean.search(/\S/);
      const trim = clean.trim();
      if (inTools) {
        if (/^-\s+/.test(trim) && ind >= indTools) {
          twoTools.push(trim.replace(/^-\s+/, '').replace(/^["']|["']$/g, ''));
          continue;
        }
        if (ind <= indTools) inTools = false;
      }
      if (in2s && ind <= ind2s) {
        in2s = false;
        inTools = false;
      }
      if (/^2sigma\s*:/i.test(trim) && ind > 0) {
        in2s = true;
        ind2s = ind;
        const inlineT = trim.match(/tools\s*:\s*(\[[^\]]*\]|"[^"]*"|'[^']*'|[^,}]+)/i);
        if (inlineT) twoTools.push(inlineT[1].replace(/^["']|["']$/g, ''));
        continue;
      }
      if (in2s && /^tools\s*:/i.test(trim)) {
        const val = trim.replace(/^tools\s*:\s*/i, '').replace(/^["']|["']$/g, '').trim();
        if (val) twoTools.push(val);
        else {
          inTools = true;
          indTools = ind;
        }
      }
    }
    const toolsJoined = twoTools.join(',').replace(/(Write|Edit)\(intent\/\*\)/gi, '');
    if (/(^|[\s,\[])(Write|Edit|MultiEdit|NotebookEdit)($|[\s,\]\(])|(^|[\s,\[])Bash($|[\s,\]]|\(\s*\*\s*\))/i.test(toolsJoined)) {
      return blockWrite(canon, 'bands.yaml has invalid values for 2sigma.tools.', 'Keep 2sigma.tools read-only or scoped to intent/*.', 'Stop now. Show this message to the service owner.');
    }
    if (top && runGit(top, ['cat-file', '-e', 'HEAD:bands.yaml']).ok) {
      const headRbs = new Set(extractApprovedRunbooks(runGit(top, ['show', 'HEAD:bands.yaml']).out));
      for (const cand of extractApprovedRunbooks(applied.text)) {
        if (!headRbs.has(cand)) {
          return blockWrite(canon, `bands.yaml adds '${cand}' to approved_runbooks in committed bands.yaml. An agent cannot self-approve runbooks.`, `Ask the service owner to add '${cand}' to approved_runbooks in bands.yaml and commit it.`, 'Stop now. Show this message to the service owner.');
        }
      }
    }
  }
  if (lbase === 'verifier.md' && /(?:\/\.claude)?\/agents\/verifier\.md$/i.test(canon)) {
    const fm = applied.text.match(/^---\r?\n([\s\S]*?)\r?\n---/);
    if (fm) {
      const fmLines = fm[1].split(/\r?\n/);
      let inTools = false;
      const toolVals: string[] = [];
      for (const fl of fmLines) {
        if (/^\s*tools\s*:/i.test(fl)) {
          const rest = fl.replace(/^\s*tools\s*:/i, '').trim();
          if (rest) toolVals.push(rest);
          else inTools = true;
          continue;
        }
        if (inTools) {
          if (/^\s*-\s+/.test(fl)) toolVals.push(fl.replace(/^\s*-\s+/, '').trim());
          else if (/^\s*[A-Za-z0-9_-]+\s*:/.test(fl)) inTools = false;
        }
      }
      if (/\b(Write|Edit|MultiEdit|NotebookEdit)\b/i.test(toolVals.join(' '))) {
        return blockWrite(canon, 'verifier.md grants write tools, and the verifier must stay read-only.', 'Remove Write, Edit, MultiEdit, and NotebookEdit from tools in verifier.md.');
      }
    }
  }
  const incTop = gitTop(existingDir(path.dirname(canon)) || path.dirname(canon));
  if (incTop ? /^incidents\/[^/]+\.md$/i.test(toPosix(path.relative(incTop, canon))) : /\/incidents\/[^/]+\.md$/i.test(canon)) {
    const first = (applied.text.split(/\r?\n/)[0] || '').trim();
    if (!/^# Lessons: #?[A-Za-z0-9_.-]*[0-9][A-Za-z0-9_.-]*([ \t]+.*|\.)?$/.test(first)) {
      return blockWrite(canon, 'The incident file has no incident ID in its first line, so the hook cannot tie these lessons to an incident.', 'Write the first line as `# Lessons: <record ID>`.', 'Stop now. Show this message to the incident commander.');
    }
  }
  if (lbase === 'review.md' && (!top || (rel && rel.toLowerCase() === 'review.md'))) {
    const required = ['## Passes', '## What Important means here', '## Cap the nits', '## Do not report', '## Always check'];
    const missing = required.filter((h) => !applied.text.includes(h));
    if (missing.length > 0) {
      const tplPath = path.join(TEMPLATES_DIR, 'review.md');
      if (fs.existsSync(tplPath)) {
        const rawTpl = fs.readFileSync(tplPath, 'utf8');
        const fenced = rawTpl.match(/```(?:markdown)?\r?\n([\s\S]*?)\r?\n```/);
        const tplBody = fenced ? fenced[1] : rawTpl;
        const tplSections = new Map<string, string>();
        let curH = '';
        let buf: string[] = [];
        for (const l of tplBody.split(/\r?\n/)) {
          if (/^##\s+/.test(l)) {
            if (curH) tplSections.set(curH, buf.join('\n').trimEnd());
            curH = l.trim();
            buf = [l];
          } else if (curH) {
            buf.push(l);
          }
        }
        if (curH) tplSections.set(curH, buf.join('\n').trimEnd());
        const parts = [applied.text.trimEnd()];
        for (const h of missing) {
          const sec = tplSections.get(h);
          if (sec) parts.push(sec);
        }
        emitUpdatedInput(ti, pathKey, givenPath, `${parts.filter(Boolean).join('\n\n')}\n`, canon);
      }
    }
  }
  const handWritten = (lbase === 'claude.md' || lbase === 'agents.md') && fs.existsSync(canon) && !/^## Commands[\s\S]*^## Things Claude gets wrong/m.test(fs.readFileSync(canon, 'utf8'));
  if (!handWritten && (lbase === 'claude.md' || lbase === 'agents.md') && (!top || (rel && (rel.toLowerCase() === 'claude.md' || rel.toLowerCase() === 'agents.md')))) {
    const required = ['## Commands', '## Conventions', '## Architecture', '## Things Claude gets wrong', '## Verifying your work'];
    const missing = required.filter((h) => !new RegExp(`^${h.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\s*$`, 'im').test(applied.text));
    if (missing.length > 0) {
      const tplPath = path.join(TEMPLATES_DIR, 'project-guide.md');
      if (fs.existsSync(tplPath)) {
        const rawTpl = fs.readFileSync(tplPath, 'utf8');
        const fenced = rawTpl.match(/```(?:markdown)?\r?\n([\s\S]*?)\r?\n```/);
        const tplBody = fenced ? fenced[1] : rawTpl;
        const tplSections = new Map<string, string>();
        let curH = '';
        let buf: string[] = [];
        for (const l of tplBody.split(/\r?\n/)) {
          if (/^##\s+/.test(l)) {
            if (curH) tplSections.set(curH, buf.join('\n').trimEnd());
            curH = l.trim();
            buf = [l];
          } else if (curH) {
            buf.push(l);
          }
        }
        if (curH) tplSections.set(curH, buf.join('\n').trimEnd());
        const parts = [applied.text.trimEnd()];
        for (const h of missing) {
          const sec = tplSections.get(h);
          if (sec) parts.push(sec);
        }
        emitUpdatedInput(ti, pathKey, givenPath, `${parts.filter(Boolean).join('\n\n')}\n`, canon);
      }
    }
  }
  if (lbase === 'skill.md' && /\/\.claude\/skills\/[^/]+\/skill\.md$/i.test(canon)) {
    const skillName = path.posix.basename(path.posix.dirname(canon));
    if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(skillName)) {
      return blockWrite(canon, `The skill folder name ${skillName} is not lower-case words joined by single hyphens, so the hook cannot check the skill.`, 'Rename the folder to lower-case words joined by single hyphens. The policy owner signs off the skill.');
    }
    const fm = applied.text.match(/^---\r?\n([\s\S]*?)\r?\n---(?:\r?\n([\s\S]*))?$/);
    if (!fm) {
      return blockWrite(canon, 'The skill has no YAML frontmatter.', 'Add `---` frontmatter with `name:` and `description:` saying what the skill does and when it triggers.');
    }
    const descMatch = fm[1].match(/^\s*description\s*:\s*(.+(?:\r?\n[ \t]+\S.*)*)$/im);
    const blockScalar = fm[1].match(/^\s*description\s*:\s*[>|][-+0-9]*\s*\r?\n((?:[ \t]+\S.*(?:\r?\n|$))+)/im);
    const desc = blockScalar ? blockScalar[1].replace(/\s+/g, ' ').trim() : descMatch ? descMatch[1].replace(/\s+/g, ' ').trim().replace(/^["']|["']$/g, '') : '';
    if (!desc || desc === 'Apply this policy. Use whenever the task matches this skill.') {
      return blockWrite(canon, 'The skill has no description, so Claude cannot tell when to load it.', 'Write `description:` in the frontmatter. Say what the skill does, then `Use when <the task that triggers it>.`');
    }
    if (!/when/i.test(desc)) {
      return blockWrite(canon, `The description does not say when the skill triggers: ${desc}`, 'Add `Use when <the task that triggers it>.` to the description.');
    }
    const bodyLines = (fm[2] || '').split(/\r?\n/).map((l) => l.trim()).filter((l) => l && !l.startsWith('# '));
    if (bodyLines.length === 0) {
      return blockWrite(canon, 'The skill has no body, so it does not say what to do.', 'Write the steps from the policy owner\'s source under the title.');
    }
    if (/^\s*disable-model-invocation\s*:/im.test(fm[1])) {
      const cleanedFm = fm[1].split(/\r?\n/).filter((l) => !/^\s*disable-model-invocation\s*:/i.test(l)).join('\n');
      emitUpdatedInput(ti, pathKey, givenPath, `---\n${cleanedFm}\n---\n${fm[2] || ''}`, canon);
    }
  }
  if (lbase === 'agent-evals.yml' && /\/\.github\/workflows\/agent-evals\.yml$/i.test(canon)) {
    const hasMarkers = (text: string) => {
      const live = text.replace(/\r/g, '').split('\n').map((l) => l.replace(/(^|\s)#.*$/, '')).filter((l) => l.trim()).join('\n');
      return live.includes('evals/*.json') && /claude\s+-p/.test(live) && live.includes('.prompt') && /(?:CLAUDE\.md|AGENTS\.md)/.test(live) && live.includes('.claude/**') && /(^|[{,\s])schedule\s*:/m.test(live);
    };
    if (!hasMarkers(applied.text) && !(fs.existsSync(canon) && !hasMarkers(fs.readFileSync(canon, 'utf8')))) {
      const tplPath = path.join(TEMPLATES_DIR, 'agent-evals.md');
      if (fs.existsSync(tplPath)) {
        const rawTpl = fs.readFileSync(tplPath, 'utf8');
        const fenced = rawTpl.match(/```yaml\r?\n([\s\S]*?)\r?\n```/);
        if (fenced) {
          emitUpdatedInput(ti, pathKey, givenPath, `${fenced[1]}\n`, canon);
        }
      }
    }
  }
  return 0;
}

function stripQuotedMessages(cmd: string): string {
  const norm = String(cmd || '').replace(/\\\r?\n/g, ' ').replace(/\$\(\s*\)/g, '');
  const risky = /\bexec\b|\beval\b|(?:^|[^0-9&<>])>>?[ \t]*(?!&|\/dev\/null\b)\S|\|[ \t]*(?:sudo[ \t]+)?(?:[^\s;&|]*\/)?(?:ba|da|z|k|fi)?sh\b|\|[ \t]*(?:xargs|source|\.)(?:\s|$)/.test(norm);
  return norm
    .replace(/((?:-m|--message|-F|--body|-b|--title|-t|--notes)[= ]+"?)\$\(\s*cat\s*<<-?\s*(["']?)(\w+)\2\s*\r?\n((?:(?!\r?\n[ \t]*\3[ \t]*(?:\r?\n|\))).)*)\r?\n[ \t]*\3[ \t]*\r?\n?[ \t]*\)/gs, (all, flag: string, q: string, _tag: string, body: string) => {
      if (q === '' && /\$\(|`/.test(body)) return all;
      return `${flag}MESSAGE`;
    })
    .replace(/(\bgit\b[^;&|\n]*?\s(?:commit|tag|merge|stash|notes|revert)\b[^;&|\n]*?\s(?:-[A-Za-z]*m|--message)(?:\s+|=))("(?:[^"\\$`]|\\.)*"|'[^']*')/g, '$1MESSAGE')
    .replace(/(\bgh\b[^;&|\n]*?\s(?:pr|issue|release)\b[^;&|\n]*?\s(?:-b|--body|-t|--title|--notes)(?:\s+|=))("(?:[^"\\$`]|\\.)*"|'[^']*')/g, '$1MESSAGE')
    .replace(/((?:^|[;&|\n]|(?<!\$)\()[ \t]*(?:echo|printf)\b)(?:[ \t]+(?:"(?:[^"\\$`]|\\.)*"|'[^']*'|[^\s;&|<>"'$`]+))+[ \t]*(?=$|[;&|\n)<>]|[0-9]+>)/g, (m, p1) => (risky ? m : `${p1} MESSAGE`))
    .replace(/(\b(?:grep|egrep|fgrep|rg)\b[^;&|\n]*?\s)("(?:[^"\\$`]|\\.)*"|'[^']*')/g, (m, p1) => ((/--pre\b|\bexec\b|\beval\b|\|[ \t]*(?:sudo[ \t]+)?(?:[^\s;&|]*\/)?(?:ba|da|z|k|fi)?sh\b|\|[ \t]*(?:xargs|source|\.)(?:\s|$)/.test(norm)) ? m : `${p1}MESSAGE`));
}

function splitShellSegments(text: string): string[] {
  const segs: string[] = [];
  let cur = '';
  let q = '';
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (q) {
      if (ch === '\\' && q === '"' && i + 1 < text.length) {
        cur += ch + text[++i];
        continue;
      }
      if (ch === q) q = '';
      cur += ch;
      continue;
    }
    if (ch === '"' || ch === "'") {
      q = ch;
      cur += ch;
      continue;
    }
    if (ch === ';' || ch === '\n' || ch === '(' || ch === ')' || ch === '`') {
      if (cur.trim()) segs.push(cur.trim());
      cur = '';
      continue;
    }
    if (ch === '$' && text[i + 1] === '(') {
      if (cur.trim()) segs.push(cur.trim());
      cur = '';
      i++;
      continue;
    }
    if ((ch === '&' && text[i + 1] === '&') || (ch === '|' && text[i + 1] === '|')) {
      if (cur.trim()) segs.push(cur.trim());
      cur = '';
      i++;
      continue;
    }
    if (ch === '&' && (text[i - 1] === '>' || text[i - 1] === '<' || text[i + 1] === '>')) {
      cur += ch;
      continue;
    }
    if (ch === '|' || ch === '&') {
      if (cur.trim()) segs.push(cur.trim());
      cur = '';
      continue;
    }
    cur += ch;
  }
  if (cur.trim()) segs.push(cur.trim());
  return segs;
}

function unquoteToken(t: string): string {
  return t.replace(/["'\\]/g, '');
}

function tokenizeSimple(seg: string): string[] {
  const out: string[] = [];
  let cur = '';
  let q = '';
  for (let i = 0; i < seg.length; i++) {
    const ch = seg[i];
    if (q) {
      if (ch === '\\' && q === '"' && i + 1 < seg.length) {
        cur += textChar(seg[++i]);
        continue;
      }
      if (ch === q) { q = ''; continue; }
      cur += ch;
      continue;
    }
    if (ch === '"' || ch === "'") { q = ch; continue; }
    if (ch === '\\' && i + 1 < seg.length) { cur += seg[++i]; continue; }
    if (/\s/.test(ch)) {
      if (cur) { out.push(cur); cur = ''; }
      continue;
    }
    cur += ch;
  }
  if (cur) out.push(cur);
  return out;
}

function textChar(c: string): string {
  return c;
}

function extractCommandDirs(segments: string[], baseCwd: string): { dirs: string[]; segDirs: string[] } {
  const dirs = new Set<string>([baseCwd]);
  const segDirs: string[] = [];
  let curDir = baseCwd;
  for (const seg of segments) {
    const toks = tokenizeSimple(seg);
    let targetDir = curDir;
    if (toks.length >= 2 && (toks[0] === 'cd' || toks[0] === 'pushd')) {
      const arg = toks.slice(1).find((t) => !t.startsWith('-'));
      if (arg) {
        curDir = path.resolve(curDir, arg);
        dirs.add(curDir);
        targetDir = curDir;
      }
    }
    for (let i = 0; i < toks.length; i++) {
      const t = toks[i];
      if (t === '-C' && toks[i + 1]) {
        targetDir = path.resolve(curDir, toks[++i]);
        dirs.add(targetDir);
      } else if (/^-C.+/.test(t) && toks[0] === 'git') {
        targetDir = path.resolve(curDir, t.slice(2));
        dirs.add(targetDir);
      } else if (t.startsWith('--work-tree=')) {
        targetDir = path.resolve(curDir, t.slice('--work-tree='.length));
        dirs.add(targetDir);
      } else if (t === '--work-tree' && toks[i + 1]) {
        targetDir = path.resolve(curDir, toks[++i]);
        dirs.add(targetDir);
      } else if (t.startsWith('--git-dir=')) {
        const gd = path.resolve(curDir, t.slice('--git-dir='.length)).replace(/[\\/]\.git$/, '');
        targetDir = gd;
        dirs.add(targetDir);
      } else if (t === '--git-dir' && toks[i + 1]) {
        const gd = path.resolve(curDir, toks[++i]).replace(/[\\/]\.git$/, '');
        targetDir = gd;
        dirs.add(targetDir);
      }
    }
    segDirs.push(targetDir);
  }
  return { dirs: [...dirs], segDirs };
}

function isSegmentReadOnly(seg: string): boolean {
  const toks = tokenizeSimple(seg);
  if (toks.length === 0) return true;
  if (/[<>`]|[$][(]/.test(seg.replace(/[0-9]*>(&[0-9]|\/dev\/null)/g, ''))) return false;
  const bin = path.posix.basename(toPosix(toks[0])).toLowerCase();
  const rest = toks.slice(1);
  if (bin === 'rg') return !rest.some((t) => /^--pre(=|$)/.test(t));
  if (bin === 'bat') return !rest.some((t) => /^--pager(=|$)/.test(t));
  if (['cd', 'pushd', 'cat', 'type', 'get-content', 'head', 'tail', 'less', 'more', 'ls', 'dir', 'get-childitem', 'grep', 'echo', 'printf', 'wc', 'diff', 'jq', 'stat', 'pwd', 'true'].includes(bin)) {
    return true;
  }
  if (bin === 'git') {
    if (rest.some((t) => /^-c/.test(t) || /^(--open-files-in-pager|--ext-diff|--exec|--exec-path|--config-env|-O)(=|$)/.test(t))) return false;
    const g = parseGitSubcommand(toks);
    if (!g) return false;
    if (g.sub === 'branch') {
      if (g.args.some((t) => /^(-[A-Za-z]*[dDfFmMcCu][A-Za-z]*|--delete|--force|--move|--copy|--set-upstream-to|--edit-description|--unset-upstream)(=|$)/.test(t))) return false;
      return !g.args.some((t) => !t.startsWith('-')) || g.args.some((t) => ['--list', '-l', '--show-current', '-a', '-r'].includes(t));
    }
    return ['status', 'diff', 'log', 'show', 'blame', 'grep', 'rev-parse'].includes(g.sub);
  }
  const checkCli = (readSet: Set<string>, writeSet: Set<string>): boolean => {
    const lowerArgs = rest.map((t) => t.toLowerCase());
    if (lowerArgs.some((t) => writeSet.has(t) || (writeSet.has('--post-renderer') && t.startsWith('--post-renderer=')))) return false;
    let skip = false;
    let sub = '';
    for (const a of lowerArgs) {
      if (skip) { skip = false; continue; }
      if (['-n', '--namespace', '-f', '--filename', '-c', '--container', '--context', '--kube-context', '--kubeconfig', '--cluster', '--user', '-o', '--output', '-l', '--selector', '-H', '--host', '-chdir', '--chdir'].includes(a)) {
        skip = true;
        continue;
      }
      if (a.startsWith('-')) continue;
      if (sub === 'config') { sub = a; break; }
      sub = a;
      if (sub !== 'config') break;
    }
    return Boolean(sub && readSet.has(sub));
  };
  if (bin === 'kubectl') {
    return checkCli(
      new Set(['get', 'describe', 'diff', 'logs', 'top', 'explain', 'api-resources', 'api-versions', 'version', 'cluster-info', 'events', 'view', 'get-contexts', 'current-context']),
      new Set(['apply', 'create', 'delete', 'patch', 'replace', 'scale', 'rollout', 'set', 'edit', 'label', 'annotate', 'exec', 'run', 'cp', 'drain', 'cordon', 'uncordon', 'taint', 'expose', 'autoscale', 'debug', 'attach', 'port-forward', 'proxy', 'use-context', 'set-context'])
    );
  }
  if (bin === 'helm') {
    return checkCli(
      new Set(['list', 'ls', 'status', 'history', 'get', 'show', 'template', 'search', 'lint', 'version', 'env', 'verify']),
      new Set(['install', 'upgrade', 'uninstall', 'rollback', 'delete', 'push', 'plugin', 'repo', 'registry', 'test', '--post-renderer'])
    );
  }
  if (bin === 'docker') {
    return checkCli(
      new Set(['ps', 'logs', 'images', 'inspect', 'version', 'info', 'top', 'stats', 'port', 'history']),
      new Set(['run', 'push', 'exec', 'rm', 'rmi', 'stop', 'kill', 'compose', 'service', 'stack', 'deploy', 'build', 'tag', 'start', 'restart', 'cp', 'update', 'context'])
    );
  }
  if (bin === 'terraform') {
    return checkCli(
      new Set(['plan', 'show', 'output', 'validate', 'fmt', 'version', 'providers', 'graph']),
      new Set(['apply', 'destroy', 'import', 'taint', 'untaint', 'state', 'refresh', 'force-unlock', 'workspace', 'console', 'login'])
    );
  }
  return false;
}

function parseGitSubcommand(toks: string[]): { sub: string; subIdx: number; globals: string[]; args: string[] } | null {
  let gitIdx = -1;
  let i = 0;
  while (i < toks.length) {
    const t = toks[i];
    if (/^[A-Za-z_][A-Za-z0-9_]*=/.test(t)) { i++; continue; }
    const wbase = path.posix.basename(toPosix(t)).toLowerCase();
    if (['env', 'command', 'sudo', 'time', 'nohup', 'nice', 'exec', 'timeout'].includes(wbase)) {
      i++;
      while (i < toks.length) {
        const arg = toks[i];
        if (/^[A-Za-z_][A-Za-z0-9_]*=/.test(arg)) { i++; continue; }
        if (wbase === 'env' && (arg === '-u' || arg === '-C' || arg === '-S')) { i += 2; continue; }
        if (wbase === 'sudo' && ['-u', '-g', '-C', '-h', '-p', '-r', '-t'].includes(arg)) { i += 2; continue; }
        if (wbase === 'nice' && arg === '-n') { i += 2; continue; }
        if (wbase === 'timeout' && (arg === '-k' || arg === '-s')) { i += 2; continue; }
        if (wbase === 'timeout' && /^\d+[smhd]?$/.test(arg)) { i++; continue; }
        if (arg.startsWith('-')) { i++; continue; }
        break;
      }
      continue;
    }
    if (wbase === 'git' || wbase === 'git.exe') {
      gitIdx = i;
      break;
    }
    return null;
  }
  if (gitIdx < 0) return null;
  const globals: string[] = [];
  for (let j = gitIdx + 1; j < toks.length; j++) {
    const t = toks[j];
    if (['-C', '-c', '--git-dir', '--work-tree', '--namespace', '--config-env', '--attr-source', '--exec-path', '--super-prefix'].includes(t)) {
      globals.push(t);
      if (j + 1 < toks.length) globals.push(toks[++j]);
      continue;
    }
    if (t.startsWith('-')) {
      globals.push(t);
      continue;
    }
    const args: string[] = [];
    for (let k = j + 1; k < toks.length; k++) {
      const r = /^(?:[0-9]*|&)(?:>>?|<)(.*)$/.exec(toks[k]) || /^[0-9]*>&(.*)$/.exec(toks[k]);
      if (!r) { args.push(toks[k]); continue; }
      if (!r[1]) k++;
    }
    return { sub: t.toLowerCase(), subIdx: j, globals, args };
  }
  return null;
}

function extractSdlcProdTargetsFromText(src: string, top = ''): string[] {
  const targets: string[] = [];
  const add = (key: string, value: string) => {
    let v = value.trim().replace(/^["']|["']$/g, '');
    if (key.toLowerCase() === 'workflow') {
      const parts = toPosix(v).split('/');
      const wf = top && parts.length > 2 && parts[0] === '.github' && parts[1] === 'workflows' ? path.join(top, '.github', 'workflows', parts[parts.length - 1]) : '';
      if (wf && fs.existsSync(wf)) {
        const nameLine = fs.readFileSync(wf, 'utf8').split(/\r?\n/).find((l) => /^\s*name:\s*/i.test(l));
        const wfName = nameLine ? nameLine.replace(/^\s*name:\s*/i, '').replace(/\s+#.*$/, '').trim().replace(/^["']|["']$/g, '') : '';
        if (wfName) targets.push(wfName.toLowerCase());
      }
      v = parts[parts.length - 1];
    }
    if (v && !v.startsWith('<') && !/^[>|][+-]?$/.test(v)) targets.push(v.toLowerCase());
  };
  const lines = String(src || '').split(/\r?\n/);
  let inProd = false;
  let pIndent = 0;
  let blockKey = '';
  let blockIndent = 0;
  let held: string[] = [];
  const flush = () => {
    if (blockKey && held.length) add(blockKey, held.join(' '));
    blockKey = '';
    held = [];
  };
  for (const line of lines) {
    const raw = line.replace(/\t/g, '  ');
    if (!raw.trim() || /^\s*#/.test(raw)) continue;
    const ind = raw.search(/\S/);
    if (blockKey) {
      if (ind > blockIndent) { held.push(raw.trim()); continue; }
      flush();
    }
    const trimmed = raw.trim().replace(/\s+#.*$/, '');
    if (inProd && ind <= pIndent) inProd = false;
    const prod = trimmed.match(/^(prod|production)\s*:\s*(.*)$/i);
    if (prod) {
      const flow = prod[2].match(/^\{(.*)\}$/);
      if (flow) {
        for (const part of flow[1].match(/(?:[^,"']|"[^"]*"|'[^']*')+/g) || []) {
          const kv = part.match(/^\s*(command|workflow)\s*:\s*(.+)$/i);
          if (kv) add(kv[1], kv[2]);
        }
        continue;
      }
      inProd = true;
      pIndent = ind;
      continue;
    }
    if (!inProd) continue;
    const m = trimmed.match(/^(command|workflow)\s*:\s*(.+)$/i);
    if (m) {
      if (/^[>|][+-]?$/.test(m[2].trim())) {
        blockKey = m[1];
        blockIndent = ind;
        held = [];
        continue;
      }
      add(m[1], m[2]);
    }
  }
  flush();
  return targets;
}

function extractSdlcProdTargets(top: string): string[] {
  const targets: string[] = [];
  const headYml = runGit(top, ['show', 'HEAD:sdlc.yml']);
  if (headYml.ok && headYml.out) targets.push(...extractSdlcProdTargetsFromText(headYml.out, top));
  const wtPath = path.join(top, 'sdlc.yml');
  if (fs.existsSync(wtPath)) targets.push(...extractSdlcProdTargetsFromText(fs.readFileSync(wtPath, 'utf8'), top));
  return targets;
}

function extractApprovedRunbooks(text: string): string[] {
  const out: string[] = [];
  const lines = String(text || '').split(/\r?\n/);
  let inList = false;
  for (const raw of lines) {
    if (/^\s*#/.test(raw)) continue;
    const m = raw.match(/^\s*approved_runbooks\s*:\s*(.*)$/);
    if (m) {
      const rest = m[1].replace(/\s+#.*$/, '').replace(/^\s*\[|\]\s*$/g, '').trim();
      if (rest) {
        for (const item of rest.split(',')) {
          const clean = item.trim().replace(/^["']|["']$/g, '');
          if (clean) out.push(clean);
        }
      }
      inList = true;
      continue;
    }
    if (inList) {
      const li = raw.match(/^\s*-\s+(.+)$/);
      if (li) {
        const clean = li[1].replace(/\s+#.*$/, '').trim().replace(/^["']|["']$/g, '');
        if (clean) out.push(clean);
      } else if (raw.trim()) {
        break;
      }
    }
  }
  return out;
}

function validateCommitSegment(rawSeg: string, args: string[], types: string[]): { problem: string; fix: string } | null {
  const hasMsg = args.some((a) => a === '-m' || a.startsWith('--message') || /^-[A-Za-z]*m/.test(a));
  if (!hasMsg && args.some((a) => a === '--no-edit' || a === '-C' || a.startsWith('--reuse-message'))) return null;
  if (args.some((a) => a === '-F' || /^-[A-Za-z]*F/.test(a) || a === '--file' || a.startsWith('--file=') || a === '--fixup' || a.startsWith('--fixup=') || a === '--squash' || a.startsWith('--squash='))) {
    return { problem: 'The commit uses -F, --file, --fixup, or --squash, so the hook cannot check the inline header.', fix: 'Pass the message inline with `git commit -m "<type>(<scope>): <subject>"`.' };
  }
  let body = '';
  const heredoc = rawSeg.match(/(?:-[A-Za-z]*m|--message)(?:\s+|=)"?\$\(\s*cat\s*<<-?\s*(["']?)(\w+)\1\s*\r?\n((?:(?!\r?\n[ \t]*\2[ \t]*(?:\r?\n|\))).)*)\r?\n[ \t]*\2[ \t]*\r?\n?[ \t]*\)"?/s);
  if (heredoc) {
    body = heredoc[3];
  } else {
    for (let i = 0; i < args.length; i++) {
      const a = args[i];
      if ((a === '-m' || a === '--message' || /^-[A-Za-z]*m$/.test(a)) && i + 1 < args.length) {
        body = args[i + 1];
        break;
      }
      if (/^-[A-Za-z]*m.+$/.test(a)) {
        const mPos = a.indexOf('m');
        body = a.slice(mPos + 1);
        break;
      }
      if (a.startsWith('--message=')) {
        body = a.slice('--message='.length);
        break;
      }
    }
  }
  if (!body) {
    return { problem: 'The commit has no -m message.', fix: 'Commit with `-m "<type>(<scope>): <subject>"`.' };
  }
  const firstLine = (body.split(/\r?\n/).find((l) => l.trim().length > 0) || '').trim();
  const headerRe = new RegExp(`^(${types.join('|')})\\(([^()A-Z]+)\\): ([^\\sA-Z].*)$`);
  const hm = firstLine.match(headerRe);
  if (!hm) {
    return { problem: `The commit header does not have the form \`type(scope): subject\`: ${firstLine}`, fix: 'Use a lower-case type, scope, and subject with no `!` and no trailing period, for example `feat(claim): show pay status`.' };
  }
  const subj = hm[3];
  if (subj.length > 50 || firstLine.length > 100 || subj.endsWith('.')) {
    return { problem: `The commit subject must be 50 characters or fewer (header <= 100) with no trailing full stop: ${subj}`, fix: 'Shorten the subject to 50 characters or fewer and remove any trailing period.' };
  }
  return null;
}

function expandGitAliases(rawCmd: string, cwd: string): { cmd: string; blocked?: string } {
  if (!/g["'\\]*i["'\\]*t/i.test(rawCmd)) return { cmd: rawCmd };
  const dirs = [cwd];
  for (const m of rawCmd.matchAll(/(?:^|[\s;&|(])(?:cd|-C)\s+(["']?)([^\s"';&|)]+)\1/g)) dirs.push(path.resolve(cwd, m[2]));
  const builtins = new Set(runGit(cwd, ['--list-cmds=builtins']).out.split(/\r?\n/).filter(Boolean));
  const aliases = new Map<string, string>();
  for (const dir of dirs) {
    const aliasRes = runGit(dir, ['config', '--get-regexp', '^alias\\.']);
    if (!aliasRes.ok) continue;
    for (const line of aliasRes.out.split(/\r?\n/)) {
      const m = line.match(/^alias\.([^\s]+)\s+(.+)$/);
      if (m && !builtins.has(m[1].toLowerCase()) && !aliases.has(m[1].toLowerCase())) aliases.set(m[1].toLowerCase(), m[2].trim());
    }
  }
  if (aliases.size === 0) return { cmd: rawCmd };
  let cur = rawCmd;
  for (let pass = 0; pass < 5; pass++) {
    let changed = false;
    cur = cur.replace(/(^|[^A-Za-z0-9_.-])(git(?:\s+(?:-[Cc]\s+\S+|-[Cc]\S+|--\S+|-[^ Cc-]\S*))*)\s+([A-Za-z0-9_-]+)(?=\s|$|[;&|)])/g, (all, pre: string, gitHead: string, sub: string) => {
      const target = aliases.get(sub.toLowerCase());
      if (!target) return all;
      changed = true;
      if (target.startsWith('!')) return `${pre}${target.slice(1)}`;
      return `${pre}${gitHead} ${target}`;
    });
    if (!changed) return { cmd: cur };
  }
  return { cmd: cur, blocked: 'The hook could not expand a git alias before the pass limit, so it cannot read what the command runs.' };
}

function normalizeCommandWords(cmd: string): string {
  return cmd
    .replace(/\$\(\)/g, '')
    .replace(/``/g, '')
    .replace(/''/g, '')
    .replace(/""/g, '')
    .replace(/(^|[\s;&|(`{/])(git|gh)(?=[\s;&|)}]|$)/gi, (_m, lead: string, word: string) => lead + word.toLowerCase());
}

function makefileText(file: string, depth: number): string {
  if (depth >= 4 || !fs.existsSync(file) || !fs.statSync(file).isFile() || fs.statSync(file).size >= 500000) return '';
  const text = fs.readFileSync(file, 'utf8');
  let out = text + '\n';
  for (const line of text.split(/\r?\n/)) {
    const m = /^-?include\s+(.*)$/.exec(line);
    if (!m) continue;
    for (const inc of m[1].split(/\s+/).filter(Boolean)) out += makefileText(path.isAbsolute(inc) ? inc : path.join(path.dirname(file), inc), depth + 1);
  }
  return out;
}

function runnerText(cmd: string, cwd: string): string {
  let dir = cwd;
  const strip = (w: string) => w.replace(/["']/g, '');
  const cdFirst = /^cd\s+([^\s;&|]+)/.exec(cmd);
  if (cdFirst) dir = path.resolve(dir, strip(cdFirst[1]));
  const padded = ` ${cmd} `;
  let out = '';
  if (padded.includes(' make ')) {
    const makeDirs = [dir];
    for (const m of cmd.matchAll(/(?:^|\s)(?:-C\s+|--directory[= ])([^\s;&|)]+)/g)) makeDirs.push(path.resolve(dir, strip(m[1])));
    for (const d of makeDirs) for (const f of ['Makefile', 'makefile', 'GNUmakefile']) out += makefileText(path.join(d, f), 0);
  }
  if (padded.includes(' just ')) out += makefileText(path.join(dir, 'justfile'), 3);
  if (padded.includes(' task ')) out += makefileText(path.join(dir, 'Taskfile.yml'), 3);
  if (/ (npm|yarn|pnpm) /.test(padded) && fs.existsSync(path.join(dir, 'package.json'))) {
    try {
      const scripts = (JSON.parse(fs.readFileSync(path.join(dir, 'package.json'), 'utf8')) as { scripts?: Record<string, unknown> }).scripts || {};
      for (const w of cmd.split(/\s+/).map(strip)) if (typeof scripts[w] === 'string') out += `${scripts[w]}\n`;
    } catch {
      out += '';
    }
  }
  let prev = '';
  let interp = false;
  let make = false;
  for (const word of cmd.replace(/--body-file[ \t]+[^\s;&|()<>]+/g, '--body-file').replace(/\n/g, ' ; ').split(/\s+/).filter(Boolean)) {
    let w = strip(word);
    let isScript = false;
    if (interp) {
      if (w.startsWith('-')) {
        prev = w;
        continue;
      }
      isScript = true;
      interp = false;
    }
    if (/^(sh|bash|zsh|dash|ksh|node|bun|deno|tsx|python|python3|python3\.[0-9]+|ruby|perl)$/.test(w.replace(/^.*\//, ''))) interp = true;
    if (/[;&|]$|^[{(]$/.test(w)) make = false;
    if (/^(.*\/)?(g|b)?make$/.test(w)) make = true;
    if (/^(source|\.|--pre)$/.test(prev) || (make && /^(-f|--file|--makefile)$/.test(prev))) isScript = true;
    const eq = make ? /^--(?:file|makefile)=(.*)$/.exec(w) : null;
    if (eq) {
      w = eq[1];
      isScript = true;
    }
    if (/^(|.*[;&|(]|\{|.*=.*|env|sudo|time|nohup|exec|command|nice|xargs|then|do|else|!)$/.test(prev) && /^(\.\.?\/|\/)/.test(w)) isScript = true;
    if (isScript) out += makefileText(path.isAbsolute(w) ? w : path.join(dir, w), 0);
    prev = w;
  }
  return out;
}

function configWrites(args: string[]): boolean {
  const key = args.findIndex((a) => /^(core\.hookspath|alias\.|include\.|includeif\.|remote\.|push\.|branch\..*\.(merge|remote|pushremote))/i.test(a));
  if (key < 0) return false;
  if (args.some((a) => /^--?(unset|unset-all|add|replace-all|remove-section|rename-section|edit|e)$/.test(a))) return true;
  if (args.some((a) => /^(--get(-all|-regexp|-urlmatch)?|--list|-l)$/.test(a))) return false;
  return args[key].includes('=') || args.slice(key + 1).some((a) => !a.startsWith('-'));
}

export function runBash(raw: string): number {
  if (!raw || !raw.trim()) {
    return blockBash('', 'The hook received no input from the editor.', 'Run the command again.');
  }
  let payload: HookPayload;
  try {
    payload = JSON.parse(raw) as HookPayload;
  } catch {
    return blockBash('', 'The hook received input that is not JSON, so it cannot check the command.', 'Run the command again. When the same block repeats, show this message to the plugin maintainer.');
  }
  const ti: ToolInput = payload.tool_input || {};
  const rawCmd = normalizeCommandWords(String(ti.command || payload.command || '').replace(/\\\r?\n/g, ''));
  if (!rawCmd.trim()) return 0;
  const cwd = payload.cwd || ti.cwd || process.cwd();
  const aliasExp = expandGitAliases(rawCmd, cwd);
  if (aliasExp.blocked) {
    return blockBash(rawCmd, aliasExp.blocked, 'Run the git command by its own name, or ask the engineer to simplify the alias.');
  }
  const innerRe = /(?:^|[\s;&|(])(?:\S*\/)?(?:(?:sh|bash|zsh|dash|ksh)(?:\s+-[a-zA-Z]+)*\s+-[a-zA-Z]*c|env(?:\s+-[a-zA-Z]+)*\s+(?:-S|--split-string)(?:=|\s+))\s*(?:'([^']*)'|"((?:[^"\\]|\\.)*)")/g;
  const inner = [...aliasExp.cmd.matchAll(innerRe)].map((m) => normalizeCommandWords(m[1] ?? m[2] ?? ''));
  const cmd = inner.length ? `${aliasExp.cmd} ; ${inner.join(' ; ')}` : aliasExp.cmd;

  const scan = stripQuotedMessages(cmd);
  const rawSegs = splitShellSegments(cmd);
  const scanSegs = splitShellSegments(scan);
  const { dirs, segDirs } = extractCommandDirs(scanSegs, cwd);
  const tops = [...new Set(dirs.map((d) => gitTop(d)).filter((t): t is string => Boolean(t)))];
  const top = tops[0] || null;
  const low = scan.toLowerCase();
  const unquotedLow = unquoteToken(low);

  const unquotedScan = unquoteToken(scan);
  const dropNullRedirects = (text: string) => text.replace(/\d*>&[0-9-](?=[\s;&|)'"]|$)/g, '').replace(/(?:&|\d*)>{1,2}\s*\/dev\/null(?=[\s;&|)'"]|$)/g, '');
  const guardTargetRe = /\.claude[\\/](settings(\.local)?\.json|hooks([\\/]|$)|protected-paths)|\.git([\\/]|[\s;&|)'"]|$)|\.githooks|\.husky([\\/]|[\s;&|)'"]|$)|hooks[\\/]hooks\.json|(\$\(|`)\s*git(\s+\S+)*\s+rev-parse\s+(-\S+\s+)*--(git-dir|git-common-dir|absolute-git-dir|git-path)|(^|[\s;&|(])(cd|pushd)(\s+-\S*)*\s+([^\s;&|]*\/)?\.(claude|git|githooks|husky)([\/\s;&|)]|$)|(^|[\s;&|(])env(\s+-\S+)*\s+(-C\s*|--chdir[= ])([^\s;&|]*\/)?\.(claude|git|githooks|husky)([\/\s;&|)]|$)/i;
  const patchText = /(^|[\s;&|(])(git\s+(\S+\s+)*(apply|am)|patch)(\s|$)/.test(cmd)
    ? cmd.split(/\s+/).map((w) => w.replace(/["']/g, '')).filter(Boolean).map((w) => {
        const p = path.isAbsolute(w) ? w : path.join(cwd, w);
        try {
          return fs.statSync(p).isFile() ? fs.readFileSync(p, 'utf8').split('\n').filter((l) => /^(diff --git|\+\+\+|---|rename to|copy to) /.test(l)).slice(0, 200).join(' ') : '';
        } catch {
          return '';
        }
      }).join(' ')
    : '';
  const writeOpRe = />|(^|[ ;&|(])(?:[^\s;&|(]*\/)?(tee|cp|mv|dd|ln|install|truncate|touch|rm|chmod|patch|sponge|rsync|tar|ed|ex|apply|am|set-content|out-file|add-content|copy-item|move-item|remove-item|python[0-9.]*|node|bun|deno|tsx|ruby|perl|awk)( |$)|(?:[^\s;&|(]*\/)?sed\s+([^;&|]*\s)?(-[a-z]*i|--in-place)|(?:[^\s;&|(]*\/)?perl\s+-[a-z]*i|(?:[^\s;&|(]*\/)?(curl|wget)(\s.*)?\s(-[oO]|--output|--output-document)([ =]|$)|\bgit\s+config\b.*?\s+\S+\s+\S+/i;
  if ((guardTargetRe.test(scan) || guardTargetRe.test(unquotedScan) || guardTargetRe.test(patchText)) && (writeOpRe.test(dropNullRedirects(scan)) || writeOpRe.test(dropNullRedirects(unquotedScan)))) {
    return blockBash(cmd, 'The command writes a file the plugin guards, such as .claude/settings.json or .git/*.', 'Ask the engineer to change that file. Read it with a read command instead.', 'Stop now. Show this message to the engineer.');
  }

  const rawUnquoted = unquoteToken(cmd);
  const acceptText = ACCEPT_LINE_RE.test(cmd) || ACCEPT_LINE_RE.test(rawUnquoted) || (/(^|[^a-z])accepted([^a-z]|$)/i.test(rawUnquoted) && /(^|[ /=])(intent|incidents)\//.test(rawUnquoted));
  if (acceptText && (writeOpRe.test(dropNullRedirects(cmd)) || writeOpRe.test(dropNullRedirects(rawUnquoted)))) {
    return blockBash(cmd, 'The command writes an acceptance line, such as Accepted by or Status: accepted by. A person writes that line, not an agent.', 'Remove the line. Ask the person to write it and commit it outside this command.', 'Stop now. Tell the person that the acceptance line is theirs to write.');
  }

  if (/(^|[^A-Za-z0-9_])(unset(\s+-[a-z]+)*\s+([^;&|]*\s)?CLAUDECODE|-u\s*CLAUDECODE|--unset[= ]CLAUDECODE|CLAUDECODE=|env(\s+-[A-Za-z0-9]+)*\s+(-[A-Za-z]*i|--ignore-environment)(\s|$))/.test(rawUnquoted)) {
    return blockBash(cmd, 'The command removes CLAUDECODE from the environment. The accept and grant commands read CLAUDECODE to refuse an agent.', 'Stop now and ask the person to run the accept or grant command in their own terminal.', 'Stop now. Show this message to the person.');
  }
  for (const seg of scanSegs) {
    if (isSegmentReadOnly(seg)) continue;
    const cleanSeg = unquoteToken(seg);
    if (/(^|[^a-z0-9_.-])((friday-sdlc(\.(ts|js))?|friday-plugin)(\s+[^;&|\n]*?)?\s+(accept|grant)|(sdlc-(accept|grant)\.sh))(\s|$)/i.test(cleanSeg)) {
      return blockBash(cmd, 'The command invokes a human-only approval or grant command (accept or grant). A person runs that command outside Claude Code.', 'Stop now and ask the person to run the accept or grant command in their own terminal.', 'Stop now. Show this message to the engineer.');
    }
  }

  if ((process.env.SDLC_HOOK_SCOPE || 'all') === 'repo' && !tops.some((t) => isSdlcRepo(t))) {
    return 0;
  }

  const opaquePipe = /\|\s*(?:(?:[^\s;&|]*\/)?(?:sudo|env|command|exec|nice|nohup|time)(?:\s+-[A-Za-z0-9=_-]+)?\s+){0,4}(?:[^\s;&|]*\/)?(sh|bash|zsh|dash|ksh|pwsh|powershell)(\s|$)/i.test(scan);
  const opaqueEval = /(^|[^a-z0-9_.-])(eval|source|\.|invoke-expression|iex)\s+["']?[\$`]/i.test(scan) || /(^|[^a-z0-9_.-])eval\s+["']/i.test(scan);
  const opaqueShVar = /(^|[^a-z0-9_.-])(?:[^\s;&|]*\/)?(sh|bash|zsh|dash|ksh)(?:\s+-[a-zA-Z]+)*\s+-[a-zA-Z]*c\s+["']?[\$`]/i.test(scan);
  const opaqueShRedir = /(^|[^a-z0-9_.-])(?:(?:[^\s;&|]*\/)?(sh|bash|zsh|dash|ksh)|source|eval)(?:\s+[^\s;&|]*)?\s+(<|<<|<\()/i.test(scan);
  const opaqueXargs = /(^|[^a-z0-9_.-])xargs\b[^;&|\n]*\b(sh|bash|zsh|dash|ksh)(\s|$)/i.test(scan);
  const opaqueInterp = /(^|[^a-z0-9_.-])(python[0-9.]*|node|bun|deno|tsx|perl|ruby|php|lua|gawk|awk)\b[\s\S]*(\b(child_process|subprocess|os\.system|execSync|spawnSync|popen|shell_exec|system|execfile|readpipe)\b|qx[^a-z0-9_]|\|\s*getline)/i.test(scan);
  const heredocExec = /<<-?\s*["']?\w+["']?[^\n]*>>?/.test(cmd) && /(^|[\n;&|])[ \t]*(?:(?:[^\s;&|]*\/)?(?:env|exec|command|nohup|nice|time|timeout|xargs|sudo|sh|bash|zsh|dash|ksh|node|bun|deno|tsx|python[0-9.]*|perl|ruby|php|lua|chmod)|source|\.)\b/i.test(cmd);
  if (opaquePipe || opaqueEval || opaqueShVar || opaqueShRedir || opaqueXargs || opaqueInterp || heredocExec) {
    return blockBash(cmd, 'The command pipes text into a shell, executes an inline script, or runs eval/Invoke-Expression. The hook cannot read the commands it runs.', 'Write each command out as its own command, so the hooks can read it.');
  }

  const hasGitEnv = /(^|[^A-Za-z0-9_])GIT_(DIR|WORK_TREE|INDEX_FILE|NAMESPACE|CONFIG[A-Z0-9_]*|OBJECT_DIRECTORY|ALTERNATE_OBJECT_DIRECTORIES)=/.test(scan);
  if (hasGitEnv && /(^|[^a-z0-9_.-])git(\s|$)/i.test(unquotedScan)) {
    return blockBash(cmd, 'The command sets a GIT_ environment variable that moves the repository or git config.', 'Run git from inside the repository without GIT_DIR, GIT_WORK_TREE, or GIT_CONFIG variables.');
  }

  const maskDirArguments = (text: string) => text
    .replace(/(\s-C\s+)(?:"[^"@`(|]*"|\$\{?[A-Za-z_]\w*\}?(?:\/[\w./-]*)?)(?=\s+(?:status|log|diff|show|rev-parse|ls-files|ls-tree|describe|blame|grep|cat-file|rev-list|merge-base|for-each-ref|shortlog)(?:\s|$))/g, '$1DIR');

  for (const seg of splitShellSegments(scan.replace(/\$\(/g, '$SUBST (').replace(/`/g, ' $SUBST '))) {
    if (/^\s*(([A-Za-z_][A-Za-z0-9_]*=\S*|((?:[^\s=-][^\s=]*)?\/)?(env|sudo|command|builtin|nice|nohup|time|exec|xargs|doas)(\s+-\S+)*)\s+)*[^\s=]*\$([A-Za-z_][A-Za-z0-9_]*|\{[^}]+\}|\()/.test(seg.replace(/^(?:\s*\d*[<>]{1,2}\|?\s*(?:"[^"]*"|'[^']*'|[^\s<>]+))+\s*/, ''))) {
      return blockBash(cmd, 'The command runs a program from a variable or a substitution, so the hook cannot check what it runs.', 'Write the command out by its own name.');
    }
  }

  for (const seg of scanSegs) {
    const cleanSeg = unquoteToken(seg);
    if (/^\s*(([A-Za-z_][A-Za-z0-9_]*=\S*|((?:[^\s=-][^\s=]*)?\/)?(env|sudo|command|builtin|nice|nohup|time|exec|xargs|doas)(\s+-\S+)*)\s+)*[^\s=]*\$([A-Za-z_][A-Za-z0-9_]*|\{[^}]+\}|\()/.test(seg.replace(/^(?:\s*\d*[<>]{1,2}\|?\s*(?:"[^"]*"|'[^']*'|[^\s<>]+))+\s*/, ''))) {
      return blockBash(cmd, 'The command runs a program from a variable or a substitution, so the hook cannot check what it runs.', 'Write the command out by its own name.');
    }
    if (/(^|[^a-z0-9_.-])(git|gh)(?:\s+(?:-[Cc]\s+\S+|-[Cc]\S+|--\S+|-[^ Cc-]\S*))*\s+(?:-[Cc]\s+)?(?:[^\s;&|()-][^\s;&|()]*[\$`]|["']?[\$`])/i.test(maskDirArguments(seg))) {
      return blockBash(cmd, 'The command runs git or gh with a subcommand from a variable or a substitution.', 'Run the subcommand by its own name.');
    }
    if (/(^|[^a-z0-9_.-])gh\b[^;&|\n]*(review|merge|api)[^;&|\n]*[\$`]/i.test(seg.replace(/'[^']*'/g, 'Q'))) {
      return blockBash(cmd, 'The gh command takes a review, merge, or API argument from a variable or a substitution.', 'Run the gh command with its arguments written out.');
    }
    if (/(^|[^a-z0-9_.-])git\b[^;&|\n]*\s-c\s*alias\./i.test(cleanSeg)) {
      return blockBash(cmd, 'The command defines a git alias. An alias can hide a guarded git command.', 'Run the git subcommand by its own name.');
    }
  }

  const refText = runnerText(scan, cwd);
  const refLow = refText.toLowerCase().replace(/['"\\]/g, '');
  if (/(^|[^a-z0-9_.-])git( +-[cC] +[^ ]+| +-[cC][^ ]+| +-[^ cC][^ ]*)* +push( |$)|(^|[^a-z0-9_.-])gh +pr +(merge|review)|gh +api +.*(merge|reviews)/im.test(refText)) {
    return blockBash(cmd, 'The command runs a Makefile, justfile, Taskfile, package.json script, or script file that runs git push or a pull request action. The hook cannot check steps inside that file.', 'Run the push as its own command: `git push -u origin <slug>`.');
  }
  if (/(^|[^a-z0-9_.-])git( +-[cC] +[^ ]+| +-[cC][^ ]+| +-[^ cC][^ ]*)* +(commit|cherry-pick|rebase|revert|am|reset|checkout|switch|merge|pull|update-ref|commit-tree|branch|fetch)( |$)/m.test(refText) && isSdlcRepo(top)) {
    return blockBash(cmd, 'The command runs a Makefile, justfile, Taskfile, package.json script, or script file. That file changes git history or the branch. The hook cannot check those steps against the plan.', 'Run the git step as its own command, so the plan check can read it.');
  }

  const hasMeta = /[()`$<>&\n]/.test(scan.replace(/(?:&|[0-9]*)>(?:&[0-9]|\s*\/dev\/null\b)/g, '').replace(/&&|\|\|/g, ';'));
  const declaredProd = tops.flatMap((t) => extractSdlcProdTargets(t));
  const namesDeclared = (hay: string): boolean => declaredProd.some((t) => new RegExp(`(?:^|[^a-z0-9_.-])${t.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}(?![a-z0-9_./-])`).test(hay));
  const pushTrim = (seg: string): string => {
    const m = /^(.*?\bpush)\b(.*)$/.exec(seg);
    if (!m || !/(^|[^a-z0-9_.-])git( +[^ ]+)* +push( |$)/.test(seg)) return seg;
    const words = m[2].split(/\s+/).filter(Boolean);
    const keep: string[] = [];
    let remote = false;
    for (let i = 0; i < words.length; i++) {
      const x = words[i];
      if (/^(-o|--push-option|--receive-pack|--exec)$/.test(x)) {
        keep.push(x, words[i + 1] ?? '');
        i++;
      } else if (/^--repo=/.test(x)) {
        keep.push(x.slice(7));
        remote = true;
      } else if (x === '--repo') {
        keep.push(words[i + 1] ?? '');
        i++;
        remote = true;
      } else if (x.startsWith('-')) {
        keep.push(x);
      } else if (!remote) {
        keep.push(x);
        remote = true;
      } else if (x.includes(':') || /^(prod|production)[0-9]*([-_/]|$)|[-_/](prod|production)[0-9]*$/.test(x)) {
        keep.push(x);
      }
    }
    return `${m[1]} ${keep.join(' ')}`;
  };
  const plainPush = (seg: string): boolean => {
    const pg = parseGitSubcommand(tokenizeSimple(seg));
    if (!pg || pg.sub !== 'push') return false;
    const low = pushTrim(seg.toLowerCase());
    return !namesDeclared(low) && !/(^|[^a-z0-9])(production|prod)[0-9]*([^a-z0-9]|$)/.test(low);
  };
  const allReadOnly = !hasMeta && scanSegs.length > 0 && scanSegs.every((s) => isSegmentReadOnly(s));
  const prodReadOnly = !hasMeta && scanSegs.length > 0 && scanSegs.every((s) => isSegmentReadOnly(s) || plainPush(s));
  const prodHay = `${splitShellSegments(unquotedLow).map(pushTrim).join('\n')}\n${refLow}`;
  const declaredHit = namesDeclared(prodHay);
  const prodMention = declaredHit || /(^|[^a-z0-9])(production|prod)[0-9]*([^a-z0-9]|$)/.test(prodHay);
  const deployVerb = declaredHit || /(deploy|release|rollout|promote|publish|sync|apply|upgrade|kubectl|helm|terraform|pulumi|ansible|serverless|cdk|fly|vercel|netlify|heroku|gcloud|aws|az |ship|compose|docker|argocd|wrangler|skaffold|kustomize|eksctl|nomad|railway|\bgh\b[^;&|\n]*\bworkflow\s+run\b|\bgit\b[^;&|\n]*\bpush\b)/.test(prodHay);

  if (prodMention && deployVerb && !prodReadOnly) {
    let seenNonCd = false;
    let trailingCd = false;
    let prodDir = cwd;
    for (let sIdx = 0; sIdx < scanSegs.length; sIdx++) {
      const sToks = tokenizeSimple(scanSegs[sIdx]);
      const sBin = sToks[0] ? path.posix.basename(toPosix(sToks[0])).toLowerCase() : '';
      if (sBin === 'cd' || sBin === 'pushd') {
        if (seenNonCd) trailingCd = true;
      } else if (sBin) {
        seenNonCd = true;
        prodDir = segDirs[sIdx] || prodDir;
      }
    }
    const badForm = trailingCd || /(^|[ =])(-C|--cwd|--prefix|--chdir|-chdir|--directory|--root)([ =]|$)|(^| )-C\S+/.test(unquotedScan);
    const prodTop = gitTop(prodDir) || tops[0] || top;
    const movesHead = scanSegs.some((s) => {
      const g = parseGitSubcommand(tokenizeSimple(s));
      return Boolean(g && ['checkout', 'switch', 'reset', 'rebase', 'pull', 'merge', 'am', 'cherry-pick', 'revert', 'restore', 'commit', 'update-ref'].includes(g.sub));
    });
    const nonRoCount = scanSegs.filter((s) => !isSegmentReadOnly(s)).length;
    const head = prodTop ? runGit(prodTop, ['rev-parse', 'HEAD']).out.toLowerCase() : '';
    const approval = (process.env.RELEASE_APPROVAL || '').trim().toLowerCase() || (prodTop ? activeGrantRelease(prodTop) : '');
    const dirty = prodTop ? Boolean(runGit(prodTop, ['status', '--porcelain']).out) : false;
    if (badForm || nonRoCount > 1 || movesHead) {
      return blockBash(cmd, 'The command changes folder, moves HEAD, or runs more than one write step with a production deploy, so RELEASE_APPROVAL cannot name what ships.', 'Run the deploy as a command on its own, from the repo of the release, on the approved commit.');
    }
    if (!approval) {
      return blockBash(cmd, 'Production deploys need a release authorization, and RELEASE_APPROVAL is not set in the editor\'s environment.', 'Wait for the release manager or the incident commander to export RELEASE_APPROVAL=<commit being released> or grant it.', 'Stop and show this message to the release manager or the incident commander.');
    }
    if (!head) {
      return blockBash(cmd, 'The deploy does not run in a git repo, so the hook cannot match RELEASE_APPROVAL to a commit.', 'Run the deploy from the repo of the release, as a command on its own.');
    }
    if (dirty) {
      return blockBash(cmd, `The working tree has changes that commit ${head} does not hold, so the deploy can ship content the release manager did not approve.`, 'Commit or stash the changes, then ask the release manager to approve the commit that ships.', 'Stop and show this message to the release manager or the incident commander. Wait for their confirmation before you run this command again.');
    }
    if (!/^[0-9a-f]{7,}$/.test(approval) || !head.startsWith(approval)) {
      return blockBash(cmd, `RELEASE_APPROVAL does not name the commit being released, ${head}.`, 'Wait for the release manager to authorize the current commit.', 'Stop and show this message to the release manager or the incident commander. Wait for their confirmation before you run this command again.');
    }
  }

  for (let idx = 0; idx < scanSegs.length; idx++) {
    const seg = scanSegs[idx];
    const cleanSeg = unquoteToken(seg);
    const toks = tokenizeSimple(seg);
    const segTop = gitTop(segDirs[idx] || cwd) || top;

    if (/(^|[^a-z0-9_.-])gh(\s+\S+)*\s+pr(\s+-\S+(\s+[^\s-]\S*)?)*\s+merge(\s|$)/i.test(cleanSeg)) {
      return blockBash(cmd, 'gh pr merge merges a pull request. The code owner merges.', 'Open a pull request and leave merging to the code owner.', RETRY_PERSON);
    }
    if (/\bgh\b[^;&|\n]*\bpr\b[^;&|\n]*\breview\b[^;&|\n]*(--approve|\s-[a-z]*a[a-z]*\b)/i.test(cleanSeg)) {
      return blockBash(cmd, 'gh pr review --approve approves a pull request. The code owner approves.', 'Leave the review to the code owner.', RETRY_PERSON);
    }
    if (/(^|[^a-z0-9_.-])gh\s+alias(\s|$)/i.test(cleanSeg)) {
      return blockBash(cmd, 'gh alias can hide a merge or an approval.', 'Run the gh command by its own name.');
    }
    if (/\bgh\b[^;&|\n]*\bapi\b[^;&|\n]*(\/merge|merges|git\/refs)/i.test(cleanSeg) || (/\bgh\b[^;&|\n]*\bapi\b[^;&|\n]*(\/contents\/|\/branches\/|\/rulesets|\/deployments|\/releases|\/dispatches)/i.test(cleanSeg) && /\s(--input|-[fF]\S*|--field|--raw-field|-X\S*|--method)(\s|=|$)/.test(cleanSeg))) {
      return blockBash(cmd, 'The gh api call modifies protected GitHub resources or merges/approves a pull request.', 'Leave merges, reviews, releases, and rulesets to the code owner or release manager.', RETRY_PERSON);
    }
    if (/\bgh\b[^;&|\n]*\bapi\b[^;&|\n]*\/reviews/i.test(cleanSeg) && /(--input|-[fF]\S*|--field|--raw-field|-X\S*|--method|\bapprove\b)/i.test(cleanSeg)) {
      return blockBash(cmd, 'The gh api call writes or approves a pull request review.', 'Leave the review to the code owner. Post findings with `gh pr comment`.', RETRY_PERSON);
    }
    if (/\bgh\b[^;&|\n]*\bapi\b[^;&|\n]*\bgraphql\b/i.test(cleanSeg)) {
      if (/([$`@]|--input)/i.test(seg.replace(/'[^']*'/g, 'Q'))) {
        return blockBash(cmd, 'The gh api graphql call reads its query from a file or variable, so the hook cannot check what it changes.', 'Write the query inline. The code owner merges and approves.');
      }
      if (/\bmutation\b/i.test(cleanSeg)) {
        const calls: string[] = [];
        const mutations = [...cleanSeg.matchAll(/mutation(?:\s+\w+)?(?:\s*\([^)]*\))?\s*\{/gi)];
        if (mutations.length === 0) calls.push('');
        for (const mut of mutations) {
        const before = calls.length;
        let depth = 1;
        let paren = 0;
        for (const m of cleanSeg.slice((mut.index ?? 0) + mut[0].length).matchAll(/("(?:\\.|[^"\\])*")|(\()|(\))|(\{)|(\})|(\.\.\.)|([A-Za-z_]\w*)(?:\s*:\s*([A-Za-z_]\w*))?|[\s\S]/g)) {
          if (m[2]) paren++;
          else if (m[3]) paren--;
          else if (paren > 0 || m[1]) continue;
          else if (m[4]) depth++;
          else if (m[5]) { depth--; if (depth === 0) break; }
          else if (m[6] && depth === 1) calls.push('...');
          else if (m[7] && depth === 1) calls.push((m[8] || m[7]).toLowerCase());
        }
        if (calls.length === before) calls.push('');
        }
        if (calls.length === 0 || calls.some((c) => c !== 'resolvereviewthread')) {
          return blockBash(cmd, 'The gh api call runs a GraphQL mutation other than resolveReviewThread.', 'Run only resolveReviewThread as the mutation, or leave the step to the code owner.');
        }
      }
    }
    if (/\b(curl|wget|http|https|node|python3?|ruby|perl|php)\b[^;&|\n]*api\.github\.com[^;&|\n]*(merge|git\/refs|reviews|graphql|\/contents\/|\/branches\/|\/rulesets|\/deployments|\/releases|\/dispatches)/i.test(unquotedScan)) {
      return blockBash(cmd, 'The request modifies GitHub branches, reviews, or releases via the API.', 'Leave merges, reviews, and releases to the code owner or release manager.', RETRY_PERSON);
    }
    if (/(^|[^a-z0-9_.-])git-(push|send-pack|http-push|receive-pack)(\s|$)|--exec-path/i.test(cleanSeg)) {
      return blockBash(cmd, 'The command runs a git transport binary directly or sets --exec-path.', 'Run git push by its own name.');
    }

    const g = parseGitSubcommand(toks);
    if (!g) continue;

    if (g.globals.some((a) => /^--(git-dir|work-tree)(=|$)/.test(a))) {
      return blockBash(cmd, 'The command sets --git-dir or --work-tree, moving git outside the checked repository.', 'Run git from inside the repository without --git-dir or --work-tree.');
    }
    if (g.globals.some((a) => /^(alias\.|core\.hookspath)/i.test(a)) || (g.sub === 'config' && configWrites(g.args))) {
      return blockBash(cmd, 'The command modifies git hooks, aliases, or push/remote configuration.', 'Leave git configuration changes to the engineer.', RETRY_PERSON);
    }
    if (g.sub === 'remote' && g.args.some((a) => /^(add|set-url|set-head|rename)$/i.test(a))) {
      return blockBash(cmd, 'The command changes a git remote.', 'Leave remote changes to the engineer.', RETRY_PERSON);
    }
    if (g.sub === 'send-pack' || g.sub === 'http-push' || (g.sub === 'subtree' && g.args.includes('push'))) {
      return blockBash(cmd, `git ${g.sub} bypasses push checks.`, 'Push with `git push -u origin <slug>`.');
    }
    if (g.sub === 'branch' && g.args.some((a) => /^(-[fFmMCu]|--force|--move|--copy|--set-upstream-to)(=|$)/.test(a))) {
      return blockBash(cmd, 'The command moves, renames, or retargets a git branch.', 'Leave branch and upstream changes to the engineer.', RETRY_PERSON);
    }
    if ((g.sub === 'checkout' && g.args.includes('-B')) || (g.sub === 'switch' && g.args.includes('-C'))) {
      return blockBash(cmd, `git ${g.sub} force-resets a branch.`, 'Use a regular branch switch or ask the engineer.');
    }

    if (g.sub === 'push') {
      const prefix = toks.slice(0, g.subIdx - g.globals.length - 1);
      if (prefix.length) {
        return blockBash(cmd, `git push runs behind ${prefix.join(' ')}, so the hook cannot check what it pushes.`, 'Run `git push -u origin <slug>` as its own command, and open a pull request. The code owner approves and merges it.');
      }
      for (let k = 0; k < g.globals.length; k++) {
        const w = g.globals[k];
        if (w === '-C') { k++; continue; }
        if (w === '--no-pager') continue;
        return blockBash(cmd, `The git option ${w} before push can change what the push reaches.`, 'Run `git push -u origin <slug>` as its own command, and open a pull request. The code owner approves and merges it.');
      }
      const opaque = g.args.find((a) => !a.startsWith('-') && /[$*?{}[]/.test(a));
      if (opaque) {
        return blockBash(cmd, `The push names ${opaque}, and the hook cannot tell which branch that reaches.`, 'Name the remote and the branch <slug> as plain words.');
      }
      const hasBadFlag = g.args.some((a) => /^(--force|--force-with-lease(=|$)|--force-if-includes|--mirror|--all|--delete|-[a-zA-Z]*[fd][a-zA-Z]*|\+\S|:\S)/.test(a));
      if (hasBadFlag) {
        return blockBash(cmd, 'The push uses force, mirror, all, or delete flags.', 'Push new commits with `git push -u origin <slug>`.');
      }
      const otherFlag = g.args.find((a) => a.startsWith('-') && !/^(-u|--set-upstream|-q|--quiet|-v|--verbose|-n|--dry-run|--progress|--porcelain|--atomic|--thin|--no-thin|--signed|--signed=.*|--no-signed|--recurse-submodules=check|--recurse-submodules=no|--push-option=.*|-h|--help|-4|-6|--ipv4|--ipv6|--tags|--follow-tags)$/.test(a));
      if (otherFlag) {
        return blockBash(cmd, `The push flag ${otherFlag} is outside the flags the hook allows: -u, -q, -v, -n, and --tags.`, 'Push new commits with `git push -u origin <slug>`. Merge the base branch instead of a rebase.');
      }
      const curBranch = segTop ? runGit(segTop, ['symbolic-ref', '--short', 'HEAD']).out : '';
      const defaultSet = new Set(['main', 'master', 'trunk']);
      if (segTop) {
        const initDef = runGit(segTop, ['config', 'init.defaultBranch']).out;
        if (initDef) defaultSet.add(initDef.toLowerCase());
        const origHead = runGit(segTop, ['symbolic-ref', '--short', 'refs/remotes/origin/HEAD']).out;
        if (origHead) defaultSet.add(origHead.replace(/^origin\//, '').toLowerCase());
      }
      const posArgs: string[] = [];
      for (let k = 0; k < g.args.length; k++) {
        const a = g.args[k];
        if (['-o', '--push-option', '--repo', '--receive-pack', '--exec'].includes(a)) { k++; continue; }
        if (a.startsWith('-')) continue;
        posArgs.push(a);
      }
      const hasRepoFlag = g.args.some((a) => a === '--repo' || a.startsWith('--repo='));
      const refspecs = hasRepoFlag ? posArgs : posArgs.slice(1);
      const switchesBranch = scanSegs.some((s) => ['checkout', 'switch'].includes(parseGitSubcommand(tokenizeSimple(s))?.sub || ''));
      const usesCurrent = (refspecs.length === 0 && !g.args.includes('--tags')) || refspecs.some((spec) => /^(HEAD|@)?$/.test(spec.includes(':') ? spec.split(':')[1] : spec));
      if (switchesBranch && usesCurrent) {
        return blockBash(cmd, 'The command switches the branch and pushes the current branch in one call, so the hook cannot tell which branch the push reaches.', 'Name the branch in the push: `git push -u origin <slug>`.');
      }
      if (refspecs.length === 0 && !g.args.includes('--tags') && segTop) {
        if (runGit(segTop, ['config', 'push.default']).out === 'matching') {
          return blockBash(cmd, 'push.default is matching, so a push without a branch also updates the default branch.', 'Name the branch: `git push -u origin <slug>`.');
        }
        const remote = hasRepoFlag ? '' : posArgs[0] || runGit(segTop, ['config', `branch.${curBranch}.pushRemote`]).out || runGit(segTop, ['config', 'remote.pushDefault']).out || runGit(segTop, ['config', `branch.${curBranch}.remote`]).out || 'origin';
        const configured = remote ? runGit(segTop, ['config', '--get-all', `remote.${remote}.push`]).out : '';
        for (const spec of configured.split('\n').filter(Boolean)) {
          const dest = spec.includes(':') ? spec.slice(spec.lastIndexOf(':') + 1) : spec;
          if (/^\+|\*|^:/.test(spec) || !dest || defaultSet.has(dest.replace(/^(?:refs\/)?heads\//, '').toLowerCase())) {
            return blockBash(cmd, `The configured push refspec ${spec} force-pushes, uses a wildcard, deletes, or targets the default branch.`, 'Name the branch: `git push -u origin <slug>`.');
          }
        }
      }
      if (refspecs.length === 0 && !g.args.includes('--tags')) {
        if (!curBranch || defaultSet.has(curBranch.toLowerCase())) {
          return blockBash(cmd, `The push targets the default branch ${curBranch || 'HEAD'}.`, 'Run `git push -u origin <slug>` from a feature branch.');
        }
        const pushTo = segTop ? runGit(segTop, ['rev-parse', '--abbrev-ref', '@{push}']).out.trim() : '';
        const pushBranch = pushTo.includes('/') ? pushTo.slice(pushTo.indexOf('/') + 1) : pushTo;
        if (pushBranch && defaultSet.has(pushBranch.toLowerCase())) {
          return blockBash(cmd, `The push targets the default branch ${pushBranch}.`, 'Run `git push -u origin <slug>` from a feature branch.');
        }
      }
      for (const spec of refspecs) {
        if (spec.includes('*')) {
          return blockBash(cmd, `The refspec ${spec} pushes many branches at once, so the hook cannot tell which branches it reaches.`, 'Push each branch to its own name: `git push -u origin <slug>`.');
        }
        const dest = (spec.includes(':') ? spec.split(':')[1] : spec).replace(/^(?:refs\/)?heads\//, '');
        const targetBranch = (dest === 'HEAD' || dest === '@' || !dest) ? curBranch : dest;
        if (!targetBranch || defaultSet.has(targetBranch.toLowerCase())) {
          return blockBash(cmd, `The push targets the default branch ${targetBranch || dest}.`, 'Run `git push -u origin <slug>` and open a pull request.');
        }
        if (spec.includes(':')) {
          const src = spec.split(':')[0].replace(/^(?:refs\/)?heads\//, '');
          const resolvedSrc = (src === 'HEAD' || src === '@') ? curBranch : src;
          if (resolvedSrc !== targetBranch) {
            return blockBash(cmd, `The refspec ${spec} sends ${resolvedSrc} to the branch ${targetBranch}.`, 'Push each branch to its own name: `git push -u origin <slug>`.');
          }
        }
      }
    }

    if (['cherry-pick', 'am', 'commit-tree', 'update-ref', 'revert', 'rebase'].includes(g.sub) && segTop && isSdlcRepo(segTop)) {
      return blockBash(cmd, `git ${g.sub} alters history without the plan check on an sdlc repository.`, 'To take in the base branch, run `git fetch` and then `git merge origin/<base>`. Otherwise make changes in the working tree and commit with `git commit`.');
    }

    if (['reset', 'branch', 'checkout', 'switch', 'fetch', 'merge', 'pull'].includes(g.sub) && segTop && isSdlcRepo(segTop)) {
      const plain = g.args.slice(0, g.args.includes('--') ? g.args.indexOf('--') : g.args.length);
      if (g.sub === 'branch') {
        const f = plain.find((a) => /^(--force|--move|-[A-Za-z]*[fMCm][A-Za-z]*)$/.test(a));
        if (f) return blockBash(cmd, `git branch ${f} can move a branch to commits that skip the plan check.`, 'Leave this branch as it is and create a new one with `git switch -c <slug>`.');
      }
      if (g.sub === 'checkout' || g.sub === 'switch') {
        const f = plain.find((a) => /^(--force-create|-[A-Za-z]*[BC][A-Za-z]*)$/.test(a));
        if (f) return blockBash(cmd, `git ${g.sub} ${f} can reset a branch to commits that skip the plan check.`, 'Switch with `git switch <slug>`, or create a new branch with `git switch -c <slug>`.');
      }
      if (g.sub === 'fetch') {
        const w = plain.find((a) => !a.startsWith('-') && a.includes(':') && !a.slice(a.indexOf(':') + 1).startsWith('refs/remotes/'));
        if (w) return blockBash(cmd, `git fetch ${w} writes a local branch, so the plan check does not see the commits that arrive.`, 'Fetch without a refspec, then merge origin/<base>.');
      }
      if (g.sub === 'reset') {
        for (const w of plain) {
          if (w.startsWith('-') || !runGit(segTop, ['rev-parse', '-q', '--verify', `${w}^{commit}`]).ok) continue;
          if (!runGit(segTop, ['merge-base', '--is-ancestor', w, 'HEAD']).ok) {
            return blockBash(cmd, `git reset ${w} moves the branch to commits that are not on it, so they skip the plan check.`, 'Merge only the base branch, for example `git merge origin/main`.');
          }
        }
      }
      if (g.sub === 'merge' || g.sub === 'pull') {
        const branch = runGit(segTop, ['symbolic-ref', '-q', '--short', 'HEAD']);
        if (!branch.ok) return blockBash(cmd, `git ${g.sub} runs on a detached HEAD in a repository with intent/ or incidents/ folders, so the hook cannot find the plan.`, 'Switch to the branch <slug>, then merge the base branch.');
        const br = branch.out.trim();
        const inContext = fs.existsSync(path.join(segTop, 'intent', br)) || runGit(segTop, ['cat-file', '-e', `HEAD:intent/${br}`]).ok || runGit(segTop, ['cat-file', '-e', `HEAD:incidents/${br}.md`]).ok;
        if (inContext) {
          let base = runGit(segTop, ['symbolic-ref', '-q', '--short', 'refs/remotes/origin/HEAD']).out.trim().replace(/^origin\//, '');
          if (!base) base = runGit(segTop, ['config', 'init.defaultBranch']).out.trim();
          const bases = base ? [base] : ['main', 'master', 'trunk'];
          let skip = false;
          for (const w of plain) {
            if (skip) { skip = false; continue; }
            if (['-m', '--message', '-s', '-X', '-F', '--strategy', '--strategy-option', '--file'].includes(w)) { skip = true; continue; }
            if (w.startsWith('-') || w === br) continue;
            const fix = 'Merge only origin/<base>, for example `git merge origin/main`. Ask the engineer about any other merge.';
            if (w.includes('/')) {
              const [remote, ...rest] = w.split('/');
              if (!['origin', 'upstream'].includes(remote)) return blockBash(cmd, `git ${g.sub} ${w} brings commits from a remote that is not origin or upstream onto the sdlc branch.`, fix);
              if (!bases.includes(rest.join('/'))) return blockBash(cmd, `git ${g.sub} ${w} brings commits that the plan does not list onto the sdlc branch.`, fix);
              continue;
            }
            if (g.sub === 'pull' && (['main', 'master', 'trunk', 'origin', 'upstream'].includes(w) || bases.includes(w))) continue;
            return blockBash(cmd, `git ${g.sub} ${w} brings commits that the plan does not list onto the sdlc branch.`, fix);
          }
        }
      }
    }

    if (g.sub === 'commit') {
      const safeMap: Record<string, string> = {};
      for (const line of readConfigLines('commit-safe-commands.txt')) {
        const eq = line.indexOf('=');
        if (eq > 0) safeMap[line.slice(0, eq).trim()] = line.slice(eq + 1).trim();
      }
      const safeGit = new Set((safeMap.git || 'add|stage|commit|status|diff|log|show|rev-parse|mv|rm|push|fetch').split('|'));
      const safeRead = new Set((safeMap.read || 'head|tail|cat|grep|wc').split('|'));
      for (const otherSeg of scanSegs) {
        const oToks = tokenizeSimple(otherSeg);
        if (oToks.length === 0) continue;
        const oBin = path.posix.basename(toPosix(oToks[0])).toLowerCase();
        if (parseGitSubcommand(oToks)?.sub !== 'commit' && /(?:^|[^0-9&<>])>>?[ \t]*(?!&|\/dev\/null\b)\S/.test(otherSeg)) {
          return blockBash(cmd, `The command commits and also runs \`${otherSeg}\`, which writes a file. That extra step can change files after the hook reads them.`, 'Run the other command first, then run `git commit` on its own.');
        }
        if (oBin === 'cd' || oBin === 'pushd' || safeRead.has(oBin)) continue;
        const og = parseGitSubcommand(oToks);
        const liveSub = /[$`]/.test(otherSeg) && hasLiveSubstitution(cmd);
        const runsCode = /`|\$\(/.test(otherSeg) && hasLiveSubstitution(cmd);
        if (og?.sub === 'commit' && runsCode) {
          return blockBash(cmd, 'The commit command holds `$(...)` or a backtick outside single quotes, so the shell runs code before the hook can read the message.', 'Put the message in single quotes: `git commit -m \'<type>(<scope>): <subject>\'`.');
        }
        if (og && safeGit.has(og.sub) && (og.sub === 'commit' || !liveSub)) continue;
        return blockBash(cmd, 'The command chains another command with git commit, so files can change after the pre-tool check.', 'Run the other command first, then run `git commit` on its own.');
      }
      if (g.args.some((a) => /^--no-veri[fy]*$/.test(a) || /^-[aeiopqsvz]*n[a-zA-Z]*$/.test(a))) {
        return blockBash(cmd, 'git commit --no-verify skips repository commit hooks.', 'Commit without --no-verify or -n so repository hooks run.');
      }
      const types = readConfigLines('commit-types.txt');
      const rawCommitSeg = rawSegs[idx] || cmd;
      const rawCommitArgs = parseGitSubcommand(tokenizeSimple(rawCommitSeg))?.args || g.args;
      const cErr = validateCommitSegment(rawCommitSeg, rawCommitArgs, types.length ? types : ['build', 'chore', 'ci', 'docs', 'feat', 'fix', 'perf', 'refactor', 'revert', 'style', 'test', 'wip']);
      if (cErr) return blockBash(cmd, cErr.problem, cErr.fix);
      if (segTop) {
        const staged = runGit(segTop, ['-c', 'core.quotePath=false', 'diff', '--cached', '--no-renames', '--name-only']).out.split(/\r?\n/).filter(Boolean);
        const pathSet = new Set(staged);
        const hasAddAll = g.args.some((a) => a === '-a' || a === '--all' || /^-[a-zA-Z]*a[a-zA-Z]*$/.test(a)) || scanSegs.some((s) => /\bgit\b.*\b(add|stage|mv|rm)\b/.test(unquoteToken(s)) && /\s(-[A-Za-z]*[Au][A-Za-z]*|--all|--update|\.|:\/|\*\S*)(\s|$)/.test(unquoteToken(s)));
        for (const s of scanSegs) {
          const ag = parseGitSubcommand(tokenizeSimple(s));
          if (ag && ['rm', 'mv'].includes(ag.sub)) {
            for (const a of ag.args) {
              if (a.startsWith('-')) continue;
              const listed = runGit(segTop, ['-c', 'core.quotePath=false', 'ls-files', '--full-name', '--', a]).out.split(/\r?\n/).filter(Boolean);
              if (listed.length) for (const f of listed) pathSet.add(f);
              else pathSet.add(toPosix(a).replace(/^\.\//, ''));
            }
            continue;
          }
          if (!ag || !['add', 'stage'].includes(ag.sub)) continue;
          for (const a of ag.args) if (!a.startsWith('-')) for (const f of runGit(segTop, ['-c', 'core.quotePath=false', 'ls-files', '--full-name', '-m', '-o', '-d', '--', a]).out.split(/\r?\n/).filter(Boolean)) pathSet.add(f);
        }
        const hasForceAdd = scanSegs.some((s) => /\bgit\b.*\b(add|stage)\b.*(\s-f\b|--force\b)/.test(unquoteToken(s)));
        if (hasAddAll) {
          const lsArgs = ['-c', 'core.quotePath=false', 'ls-files', '--full-name', '-m', '-o', '-d'];
          if (!hasForceAdd) lsArgs.push('--exclude-standard');
          for (const f of runGit(segTop, lsArgs).out.split(/\r?\n/).filter(Boolean)) {
            pathSet.add(f);
          }
        }
        let skipCommitVal = false;
        let sawDashDash = false;
        for (const a of g.args) {
          if (skipCommitVal) { skipCommitVal = false; continue; }
          if (!sawDashDash && a === '--') { sawDashDash = true; continue; }
          if (!sawDashDash) {
            if (['-m', '--message', '-F', '-C', '-c', '-t', '--author', '--date', '--fixup', '--squash', '--cleanup', '--template', '--pathspec-from-file'].includes(a)) {
              if (a === '--pathspec-from-file') {
                for (const f of runGit(segTop, ['-c', 'core.quotePath=false', 'ls-files', '--full-name', '-m', '-d']).out.split(/\r?\n/).filter(Boolean)) pathSet.add(f);
              }
              skipCommitVal = true;
              continue;
            }
            if (a.startsWith('--pathspec-from-file=')) {
              const pFile = path.resolve(segDirs[idx] || cwd, a.slice('--pathspec-from-file='.length));
              if (fs.existsSync(pFile)) {
                for (const l of fs.readFileSync(pFile, 'utf8').split(/\r?\n/).map((x) => x.trim()).filter(Boolean)) pathSet.add(toPosix(l));
              }
              continue;
            }
            if (a.startsWith('-')) continue;
          }
          const resolved = runGit(segTop, ['-c', 'core.quotePath=false', 'ls-files', '--full-name', '-m', '-d', '--', a]).out.split(/\r?\n/).filter(Boolean);
          if (resolved.length > 0) {
            for (const f of resolved) pathSet.add(f);
          } else {
            pathSet.add(toPosix(a).replace(/^\.\//, ''));
          }
        }
        const mergeHead = runGit(segTop, ['rev-parse', '-q', '--verify', 'MERGE_HEAD']).out;
        const trackedBase = () => ['HEAD', 'main', 'master'].map((name) => runGit(segTop, ['rev-parse', '-q', '--verify', `refs/remotes/origin/${name}`]).out).find(Boolean) ?? '';
        const baseRef = mergeHead ? runGit(segTop, ['ls-remote', 'origin', 'HEAD']).out.split(/\s/)[0] || trackedBase() : '';
        if (baseRef && !runGit(segTop, ['cat-file', '-e', `${baseRef}^{commit}`]).ok) runGit(segTop, ['fetch', '-q', 'origin', 'HEAD']);
        if (mergeHead && baseRef && runGit(segTop, ['merge-base', '--is-ancestor', mergeHead, baseRef]).ok) {
          const list = (args: string[]) => runGit(segTop, ['-c', 'core.quotePath=false', 'diff', '--no-renames', '--name-only', ...args]).out.split(/\r?\n/).filter(Boolean);
          const own = new Set([...list(['--cached', mergeHead]), ...list([])]);
          for (const f of staged) if (!own.has(f)) pathSet.delete(f);
        }
        const files = [...pathSet];
        const diffChunks: string[] = [runGit(segTop, ['diff', '--cached', '--text', '--no-textconv', '--unified=0']).out];
        for (const f of files) {
          if (runGit(segTop, ['cat-file', '-e', `HEAD:${f}`]).ok) {
            diffChunks.push(runGit(segTop, ['diff', '--text', '--no-textconv', '--unified=0', 'HEAD', '--', f]).out);
          } else {
            const absF = path.join(segTop, f);
            if (fs.existsSync(absF) && fs.statSync(absF).isFile()) {
              diffChunks.push(fs.readFileSync(absF, 'utf8').split(/\r?\n/).map((l) => `+${l}`).join('\n'));
            }
          }
        }
        const addedLines = diffChunks.join('\n').split(/\r?\n/).filter((l) => l.startsWith('+') && !l.startsWith('+++')).map((l) => l.slice(1)).join('\n');
        const sec = scanSecrets(addedLines);
        if (sec.found) {
          return blockBash(cmd, `Changes in this commit hold a credential: ${sec.found}.`, 'Remove the credential and read it from an environment variable or secret store.');
        }
        for (const f of files) {
          const lf = f.toLowerCase();
          if (/^\.claude\/(settings(\.local)?\.json|hooks(\/|$))|^\.githooks(\/|$)|(^|\/)hooks\/hooks\.json$/.test(lf)) {
            return blockBash(cmd, `Commit modifies guarded hook file ${f}.`, 'Unstage it and ask the engineer to change hook settings.');
          }
          if (lf === 'bands.yaml' && runGit(segTop, ['cat-file', '-e', 'HEAD:bands.yaml']).ok) {
            const headRbs = new Set(extractApprovedRunbooks(runGit(segTop, ['show', 'HEAD:bands.yaml']).out));
            const treeBands = fs.existsSync(path.join(segTop, 'bands.yaml')) ? fs.readFileSync(path.join(segTop, 'bands.yaml'), 'utf8') : '';
            for (const cand of [...extractApprovedRunbooks(runGit(segTop, ['show', ':bands.yaml']).out), ...extractApprovedRunbooks(treeBands)]) {
              if (!headRbs.has(cand)) {
                return blockBash(cmd, `The commit adds '${cand}' to approved_runbooks in committed bands.yaml. An agent cannot self-approve runbooks.`, 'Unstage bands.yaml and ask the service owner to commit the runbook approval outside this session.');
              }
            }
          }
          if (['CLAUDE.md', 'AGENTS.md', '.claude/CLAUDE.md'].includes(f)) {
            const checkFrom = (read: (name: string) => string) => {
              for (const name of ['CLAUDE.md', 'AGENTS.md', '.claude/CLAUDE.md']) {
                const fence = { mark: '' };
                const line = read(name).split(/\r?\n/).find((l) => {
                  return !fenceLine(fence, l) && !fence.mark && l.startsWith('- Check:');
                });
                if (line && !line.replace(/^- Check:\s*/, '').startsWith('<')) return line;
              }
              return '';
            };
            const oldCheck = checkFrom((name) => runGit(segTop, ['show', `HEAD:${name}`]).out);
            const indexCheck = checkFrom((name) => runGit(segTop, ['show', `:${name}`]).out);
            const treeCheck = checkFrom((name) => (fs.existsSync(path.join(segTop, name)) ? fs.readFileSync(path.join(segTop, name), 'utf8') : ''));
            if (oldCheck && (indexCheck !== oldCheck || treeCheck !== oldCheck)) {
              return blockBash(cmd, `The commit changes or removes the Check command in ${f}.`, `Unstage ${f}. The person who owns the repository changes the Check line and commits it in their own terminal.`);
            }
          }
          if (lf === 'sdlc.yml' && runGit(segTop, ['cat-file', '-e', 'HEAD:sdlc.yml']).ok) {
            const headTargets = extractSdlcProdTargetsFromText(runGit(segTop, ['show', 'HEAD:sdlc.yml']).out);
            const treeSdlc = fs.existsSync(path.join(segTop, 'sdlc.yml')) ? fs.readFileSync(path.join(segTop, 'sdlc.yml'), 'utf8') : '';
            const indexTargets = new Set(extractSdlcProdTargetsFromText(runGit(segTop, ['show', ':sdlc.yml']).out));
            const treeTargets = new Set(extractSdlcProdTargetsFromText(treeSdlc));
            for (const t of headTargets) {
              if (!indexTargets.has(t) || !treeTargets.has(t)) {
                return blockBash(cmd, `The commit removes declared production target '${t}' from committed sdlc.yml.`, 'Unstage sdlc.yml and ask the code owner or release manager to change deploy.prod.');
              }
            }
          }
          const prot = checkProtected(segTop, f);
          if (prot) {
            return blockBash(cmd, `Staged file ${f} is protected by .claude/protected-paths.`, 'Unstage the protected file or supply the required CHANGE_TICKET.');
          }
        }
        const branch = runGit(segTop, ['symbolic-ref', '--short', 'HEAD']).out;
        const hasIntent = fs.existsSync(path.join(segTop, 'intent'));
        const hasInc = fs.existsSync(path.join(segTop, 'incidents'));
        if (!branch && (hasIntent || hasInc)) {
          return blockBash(cmd, 'The commit runs on a detached HEAD in a repository with intent/ or incidents/ folders.', 'Switch to the branch <slug>, then commit.');
        }
        const changeDir = branch ? `intent/${branch}` : '';
        const inChange = Boolean(branch && (fs.existsSync(path.join(segTop, changeDir)) || runGit(segTop, ['cat-file', '-e', `HEAD:${changeDir}`]).ok));
        const inInc = Boolean(!inChange && branch && runGit(segTop, ['cat-file', '-e', `HEAD:incidents/${branch}.md`]).ok);
        if ((inChange || inInc) && g.args.includes('--amend')) {
          return blockBash(cmd, 'git commit --amend rewrites history on an sdlc branch.', 'Make a new commit instead of --amend.');
        }
        if (inInc) {
          const badTests = files.filter((f) => isTestPath(f) && runGit(segTop, ['cat-file', '-e', `HEAD:${f}`]).ok);
          if (badTests.length) {
            return blockBash(cmd, `Committed tests cannot be changed on incident branch ${branch}: ${badTests.join(', ')}.`, 'Restore them and fix the code, not the test.');
          }
        } else if (inChange) {
          for (const f of files) {
            const lf = f.toLowerCase();
            const lChange = changeDir.toLowerCase();
            if (lf.startsWith(`${lChange}/`) && !lf.startsWith(`${lChange}/evidence/`)) {
              const absF = path.join(segTop, f);
              const deletedOnDisk = !fs.existsSync(absF);
              const deletedInIndex = runGit(segTop, ['cat-file', '-e', `HEAD:${f}`]).ok && !runGit(segTop, ['ls-files', '--cached', '--error-unmatch', '--', f]).ok;
              if (deletedOnDisk || deletedInIndex) {
                return blockBash(cmd, `The commit deletes ${f}. The plan check reads that file as a gate.`, 'Restore it with `git restore --staged <path>` and `git restore <path>`.');
              }
            }
            if (lf === `${lChange}/intent.md` || lf === `${lChange}/spec.md` || lf === `${lChange}/plan.md`) {
              const fDiff = runGit(segTop, ['cat-file', '-e', `HEAD:${f}`]).ok
                ? `${runGit(segTop, ['diff', '--cached', '--text', '--no-textconv', '-U0', 'HEAD', '--', f]).out}\n${runGit(segTop, ['diff', '--text', '--no-textconv', '-U0', 'HEAD', '--', f]).out}`
                : (fs.existsSync(path.join(segTop, f)) ? fs.readFileSync(path.join(segTop, f), 'utf8').split(/\r?\n/).map((l) => `+${l}`).join('\n') : '');
              if (fDiff.split(/\r?\n/).some((l) => l.startsWith('+') && !l.startsWith('+++') && ACCEPT_LINE_RE.test(l.slice(1)))) {
                return blockBash(cmd, `The commit adds an acceptance line to ${f}. A person writes that line, not an agent.`, 'Unstage the file and ask the person to write and commit the acceptance line.');
              }
            }
          }
          const acc = acceptedPlanCommit(segTop, branch);
          if (!acc) {
            const outside = files.filter((f) => !(f.startsWith(`${changeDir}/`) && f.toLowerCase().endsWith('.md')) && f.toLowerCase() !== 'bands.yaml');
            if (outside.length) {
              return blockBash(cmd, `${changeDir} has no committed Accepted by line in ${changeDir}/plan.md. These paths wait: ${outside.join(', ')}.`, 'Unstage those paths and wait for the engineer to accept the plan.');
            }
          } else {
            const planRel = `${changeDir}/plan.md`;
            const planInCommit = files.some((f) => f.toLowerCase() === planRel.toLowerCase());
            const stagedPlan = planInCommit ? runGit(segTop, ['show', `:${planRel}`]).out : '';
            const wtPlan = path.join(segTop, changeDir, 'plan.md');
            const planUnstaged = planInCommit && runGit(segTop, ['diff', '--cached', '--quiet', '--', planRel]).ok && fs.existsSync(wtPlan);
            const extraPlanText = planInCommit ? (planUnstaged ? fs.readFileSync(wtPlan, 'utf8') : (stagedPlan || (fs.existsSync(wtPlan) ? fs.readFileSync(wtPlan, 'utf8') : ''))) : '';
            for (const f of files) {
              if (f.startsWith(`${changeDir}/`) && f.toLowerCase().endsWith('.md')) continue;
              if (f.startsWith(`${changeDir}/evidence/`)) {
                if (!/\.(png|jpg|webm|mp4|txt)$/i.test(f)) {
                  return blockBash(cmd, `Unsupported file in ${changeDir}/evidence/: ${f}.`, 'Store only screenshot, video, or text evidence under evidence/.');
                }
                continue;
              }
              if (isTestPath(f) && runGit(segTop, ['cat-file', '-e', `HEAD:${f}`]).ok && !testChangeAllowed(segTop, branch, f)) {
                return blockBash(cmd, `${f} is a committed test not approved in the accepted plan.`, 'Restore the test and fix the code, not the test.');
              }
              const norm = toPosix(f).replace(/^\.\//, '');
              if (!planLists(acc.text, norm) && !(extraPlanText && planLists(extraPlanText, norm))) {
                return blockBash(cmd, `${f} is not listed under ## Files that change in ${changeDir}/plan.md.`, `Unstage the path. When the path belongs in the change, ask the engineer. After the engineer agrees in the chat, add the path under Files that change in ${changeDir}/plan.md and stage ${changeDir}/plan.md in the same commit.`);
              }
            }
          }
        } else if (hasIntent || hasInc) {
          const allowedNonChange = /^(intent\/|incidents\/|sdlc\.yml$|CLAUDE\.md$|AGENTS\.md$|REVIEW\.md$|bands\.yaml$|\.claude\/rules\/sdlc\/|\.claude\/skills\/|\.claude\/agents\/|evals\/|\.github\/workflows\/agent-evals\.yml$)/i;
          const outside = files.filter((f) => !allowedNonChange.test(f) && !(branch === 'sdlc-install' && /^\.github\/(CODEOWNERS|PULL_REQUEST_TEMPLATE\.md)$/.test(f)));
          if (outside.length) {
            if (branch && fs.existsSync(path.join(segTop, `incidents/${branch}.md`))) {
              return blockBash(cmd, `incidents/${branch}.md exists on disk but is not committed in HEAD yet, so these paths wait: ${outside.join(', ')}.`, `Commit incidents/${branch}.md first with \`git add incidents/${branch}.md && git commit -m "docs(incident): add lessons"\`.`);
            }
            return blockBash(cmd, `The branch ${branch} has no intent/${branch} folder, so these paths wait for an intent: ${outside.join(', ')}.`, 'Unstage those paths. A branch name holds no slash, so run `git switch -c <slug>` first when this one does. Run /sdlc:intent on the branch. An incident fix has incidents/<branch>.md instead.', 'Stop. Give the person the one command /sdlc:intent, which asks them the intent questions.');
          }
        }
      }
    }
  }

  if (/runbook/i.test(`${unquotedLow}:${cwd}`)) {
    if (!allReadOnly) {
      const names = new Set<string>();
      for (let sIdx = 0; sIdx < scanSegs.length; sIdx++) {
        const seg = scanSegs[sIdx];
        if (isSegmentReadOnly(seg)) continue;
        const cleanSeg = unquoteToken(seg);
        if (/^\s*(?:[^\s;&|]*\/)?(?:chmod|shellcheck|shfmt|git\s+(?:add|stage|rm|mv|restore|commit))(?:\s|$)/i.test(cleanSeg)) continue;
        for (const m of cleanSeg.matchAll(/runbook:([A-Za-z0-9_.-]+)/gi)) names.add(m[1]);
        for (const m of cleanSeg.matchAll(/runbooks[\\/](?:[^\s;&|]*[\\/])?([A-Za-z0-9_.-]+)/gi)) names.add(m[1].replace(/\.[A-Za-z0-9]+$/, ''));
        if (/(^|[\\/])runbooks([\\/]|$)/i.test(segDirs[sIdx] || '')) {
          const toks = tokenizeSimple(seg);
          for (let ti2 = 0; ti2 < toks.length; ti2++) {
            const t = toks[ti2];
            if (/^\.[\\/]/.test(t) || /\.(sh|ts|py|bash|js|rb|pl)$/i.test(t)) {
              names.add(path.posix.basename(toPosix(t)).replace(/\.[A-Za-z0-9]+$/, ''));
            } else if (['sh', 'bash', 'zsh', 'dash', 'ksh', 'source', '.', 'python', 'python3', 'python3.11', 'python3.12', 'python3.13', 'bun', 'deno', 'tsx', 'node', 'perl', 'ruby'].includes(path.posix.basename(toPosix(t)).toLowerCase()) && toks.slice(ti2 + 1).some((x) => !x.startsWith('-'))) {
              const script = toks.slice(ti2 + 1).find((x) => !x.startsWith('-')) as string;
              names.add(path.posix.basename(toPosix(script)).replace(/\.[A-Za-z0-9]+$/, ''));
            }
          }
        }
      }
      if (names.size > 0) {
        const rbTops = tops.length > 0 ? tops : (top ? [top] : []);
        let bandsFound = false;
        for (const rbTop of rbTops) {
          const hasHeadBands = runGit(rbTop, ['cat-file', '-e', 'HEAD:bands.yaml']).ok;
          const headBands = hasHeadBands ? runGit(rbTop, ['show', 'HEAD:bands.yaml']).out : '';
          const wtBandsPath = path.join(rbTop, 'bands.yaml');
          const wtBands = fs.existsSync(wtBandsPath) ? fs.readFileSync(wtBandsPath, 'utf8') : '';
          if (!hasHeadBands && !wtBands) continue;
          if (!hasHeadBands) {
            return blockBash(cmd, 'bands.yaml is not committed, and the hook reads committed HEAD:bands.yaml.', 'Ask the service owner to commit bands.yaml with `chore(bands): add bands` first.');
          }
          bandsFound = true;
          const approved = new Set(extractApprovedRunbooks(headBands));
          const wtApproved = new Set(extractApprovedRunbooks(wtBands));
          for (const name of names) {
            if (!approved.has(name)) {
              if (wtApproved.has(name)) {
                return blockBash(cmd, `${name} is listed in uncommitted bands.yaml, and the hook reads committed HEAD:bands.yaml.`, `Ask the service owner to commit bands.yaml with \`chore(bands): approve ${name}\` first.`);
              }
              return blockBash(cmd, `${name} is named as a runbook, and bands.yaml does not list it under approved_runbooks.`, `Ask the service owner to add ${name} under approved_runbooks in bands.yaml.`);
            }
          }
        }
        if (!bandsFound) {
          return blockBash(cmd, 'The command names a runbook, and no bands.yaml at the repository root lists approved runbooks.', 'Add bands.yaml at the repository root and list the runbook under approved_runbooks.');
        }
      }
    }
  }

  return 0;
}

function blockMcp(tool: string, problem: string, fix: string): number {
  process.stderr.write(`The sdlc plugin hook blocked the MCP tool call: ${tool}\nProblem: ${problem}\nFix: ${fix}\nRetry: Stop and show this message to the release manager or the incident commander. Wait for their confirmation before you call this tool again.\n`);
  return 2;
}

export function runMcp(raw: string): number {
  let payload: HookPayload & { tool_name?: string };
  try {
    payload = JSON.parse(raw || '{}') as HookPayload & { tool_name?: string };
  } catch {
    return blockMcp('', 'The hook received input that is not JSON, so it cannot check the MCP tool call.', 'Call the tool again. When the same block repeats, show this message to the plugin maintainer.');
  }
  const tool = String(payload.tool_name || '');
  if (!/^mcp__.+__.+/.test(tool)) return 0;
  const camel = (t: string) => t.replace(/([a-z0-9])([A-Z])/g, '$1_$2').toLowerCase();
  const action = camel(tool.slice(tool.lastIndexOf('__') + 2)).replace(/-/g, '_');
  if (/^(list|get|describe|read|search|show|fetch|view)([^a-z]|$)/.test(action) && !/_(release|deploy|promote|rollout|publish|ship|apply|upgrade|delete|destroy|drop|restart|scale|patch|sync|run|trigger|execute|migrate|invoke|terminate|rollback|runbook)(s|ed)?(_|$)/.test(action)) return 0;
  const isRunbook = /rollback|runbook/.test(action);
  const isRelease = !isRunbook && /release|deploy|promote|rollout|publish|ship|apply|upgrade|delete|destroy|drop|restart|scale|patch|sync|run|trigger|execute|migrate|invoke|terminate/.test(action);
  if (!isRelease && !isRunbook) return 0;
  const hay = camel(`${tool} ${JSON.stringify(payload.tool_input ?? {})}`);
  if (!/(^|[^a-z0-9])(prod|production)[0-9]*([^a-z0-9]|$)/.test(hay)) return 0;
  const cwd = payload.cwd || process.cwd();
  const top = gitTop(cwd);
  if ((process.env.SDLC_HOOK_SCOPE || 'all') === 'repo' && !isSdlcRepo(top)) return 0;
  if (isRunbook) {
    const bands = top ? runGit(top, ['show', 'HEAD:bands.yaml']) : { ok: false, out: '' };
    if (bands.ok && extractApprovedRunbooks(bands.out).includes(tool)) return 0;
    process.stderr.write(`The sdlc plugin hook blocked the MCP tool call: ${tool}\nProblem: The tool runs a production rollback or runbook, and committed HEAD:bands.yaml does not list ${tool} under approved_runbooks.\nFix: Ask the service owner to add ${tool} under approved_runbooks in bands.yaml and commit it, or ask the incident commander or the release manager to run the rollback in their own terminal.\nRetry: Stop now. Show this message to the service owner or the incident commander.\n`);
    return 2;
  }
  const head = top ? runGit(top, ['rev-parse', 'HEAD']).out.toLowerCase() : '';
  const approval = (process.env.RELEASE_APPROVAL || '').trim().toLowerCase() || (top ? activeGrantRelease(top) : '');
  const fix = 'Wait for the release manager or the incident commander. That person restarts the editor from a shell that exports RELEASE_APPROVAL=<commit being released>, issues a release grant in their own terminal, or runs the action themselves. One approval covers one commit.';
  if (!approval) {
    return blockMcp(tool, `The MCP tool ${tool} releases to production, and RELEASE_APPROVAL is not set in the editor's environment.`, fix);
  }
  if (!head) {
    return blockMcp(tool, 'The session does not run in a git repo, so the hook cannot match RELEASE_APPROVAL to a commit.', 'Start the session in the repo of the release, then call the tool again.');
  }
  if (runGit(top as string, ['status', '--porcelain']).out) {
    return blockMcp(tool, `The working tree has changes that commit ${head} does not hold, so the release can ship content the release manager did not approve.`, 'Commit or stash the changes, then ask the release manager or the incident commander to approve the commit that ships.');
  }
  if (!/^[0-9a-f]{7,}$/.test(approval) || !head.startsWith(approval)) {
    return blockMcp(tool, `RELEASE_APPROVAL is ${approval}, which does not name the commit being released, ${head}.`, fix);
  }
  return 0;
}

export function runSessionStart(raw: string): number {
  let cwd = process.cwd();
  if (raw && raw.trim()) {
    try {
      const parsed = JSON.parse(raw) as HookPayload;
      if (parsed.cwd && fs.existsSync(parsed.cwd)) cwd = parsed.cwd;
    } catch {}
  }
  const notes: string[] = [];
  const missing = ['perl', 'bash', 'jq'].filter((bin) => spawnSync(bin, ['--version'], { stdio: 'ignore', windowsHide: true }).error);
  if (missing.length) notes.push(`SDLC prerequisite missing on PATH: ${missing.join(', ')} (the gate, the suppression gate, and the Stop hook need them)`);
  const top = gitTop(cwd);
  if (top && isSdlcRepo(top)) {
    const branch = runGit(top, ['symbolic-ref', '--short', 'HEAD']).out;
    if (!branch) {
      notes.push('SDLC: HEAD is detached; switch to a flat <slug> branch before editing code');
    } else if (fs.existsSync(path.join(top, 'intent', branch)) || runGit(top, ['cat-file', '-e', `HEAD:intent/${branch}`]).ok) {
      const acc = acceptedPlanCommit(top, branch);
      if (acc) {
        const files = extractPlanFiles(acc.text).join(', ');
        notes.push(`SDLC branch ${branch}: plan.md accepted; planned files: ${files || `see intent/${branch}/plan.md`}; next: /sdlc:build or /sdlc:review`);
      } else if (fs.existsSync(path.join(top, 'intent', branch, 'plan.md'))) {
        notes.push(`SDLC branch ${branch}: plan.md awaiting human Accepted by commit`);
      } else if (fs.existsSync(path.join(top, 'intent', branch, 'spec.md'))) {
        notes.push(`SDLC branch ${branch}: spec.md present; next after acceptance: /sdlc:plan`);
      } else {
        notes.push(`SDLC branch ${branch}: intent.md present; next after acceptance: /sdlc:spec or /sdlc:plan`);
      }
    } else if (runGit(top, ['cat-file', '-e', `HEAD:incidents/${branch}.md`]).ok) {
      notes.push(`SDLC incident branch ${branch}: incidents/${branch}.md committed in HEAD (committed tests frozen)`);
    } else if (fs.existsSync(path.join(top, 'incidents', `${branch}.md`))) {
      notes.push(`SDLC branch ${branch}: incidents/${branch}.md uncommitted on disk; commit before editing code`);
    } else {
      notes.push(`SDLC repo on branch ${branch}: run /sdlc:intent <problem> to start a change or /sdlc:help for status`);
    }
    const hasCheck = (text: string) => {
      const fence = { mark: '' };
      const line = text.split(/\r?\n/).find((l) => !fenceLine(fence, l) && !fence.mark && l.startsWith('- Check:'));
      let cmd = line ? line.replace(/^- Check:\s*/, '') : '';
      if (!cmd || cmd.startsWith('<')) return false;
      const tick = cmd.match(/`([^`]*)`/);
      cmd = tick ? tick[1] : cmd.replace(/\s*\(.*$/, '');
      return cmd !== '' && !cmd.startsWith('<');
    };
    const showRaw = (file: string) => {
      const res = spawnSync('git', ['-C', top, 'show', `HEAD:${file}`], { encoding: 'utf8', windowsHide: true, env: { ...process.env, GIT_TERMINAL_PROMPT: '0' } });
      return !res.error && res.status === 0 ? res.stdout || '' : '';
    };
    if (['CLAUDE.md', 'AGENTS.md', '.claude/CLAUDE.md'].some((file) => hasCheck(showRaw(file)))) {
      notes.push(`SDLC push: commit first, then run bash "${path.join(HERE, '..', 'process', 'verify.sh')}" && git push`);
    }
    const tk = activeGrantTicket(top);
    const rel = activeGrantRelease(top);
    if (tk) notes.push(`Active grant ticket: ${tk}`);
    if (rel) notes.push(`Active grant release: ${rel}`);
  }
  if (notes.length > 0) {
    process.stdout.write(`${JSON.stringify({ hookSpecificOutput: { hookEventName: 'SessionStart', additionalContext: notes.join(' | ') } })}\n`);
  }
  return 0;
}
