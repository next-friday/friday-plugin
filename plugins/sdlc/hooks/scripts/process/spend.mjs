#!/usr/bin/env node
import { createHash } from "node:crypto";
import { execFileSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join, resolve } from "node:path";

const input = JSON.parse(readFileSync(0, "utf8"));
const command = input.tool_input?.command ?? "";
const cwd = input.cwd ?? process.cwd();

const PAID =
  /\b(railway|doppler|op|infisical)\s+run\b|\b[A-Z][A-Z0-9_]*_API_KEY\b|generativelanguage\.googleapis|api\.(openai|anthropic)\.com|\bclaude\s+(-p|--print|plugin\s+eval)\b/;
const CHECK_TOOL = /\b(vitest|jest|pytest|playwright test|go test|cargo test|eslint|tsc)\b/;
const RUNNER = /^(npx|bunx|pnpm|yarn|npm|bun|uv|poetry|pipenv|pdm|python[\d.]*|node|bash|sh|zsh|time|timeout|env|cross-env|dotenv|sudo|nice|nohup|exec|command|stdbuf|xvfb-run)$/;
const SHELL_WORD = /^([A-Za-z_]\w*=.*|then|do|else|elif|if|while|until|!|\{)$/;
const RUNNER_WORD = /^(-.*|run|exec|x|dlx|workspaces|foreach|\d+[smhd]?)$/;
const RUNNER_VALUE_FLAG = /^(-p|--package|--with|--extra|--group|--python|-W|-X|-u|workspace)$/;
const LINT =
  /^\s*((npx|bunx|uvx|pnpm|pnpm exec|yarn|uv run|poetry run|python3? -m)\s+)?(prettier|eslint|biome|stylelint|ruff|black|isort|flake8|mypy|pyright|shellcheck|shfmt|tsc|node --check)(\s+(--(write|check|fix|quiet|diff|cache|noEmit|list-different|no-[\w-]+)|-[wlq]|[^\s-]\S*))*\s*$/;
const FILE_STEP = /^\s*(cd|mv|cp|rm|chmod|touch|mkdir|git add)\s/;
const HARMLESS_END = /\d?>&\d|&?\d?>\s*\/dev\/null|\|\s*(tail|head|grep|wc)\b[^|;&\n<>$`(]*/g;
const PASSES_ON = /[<>`]|\$\(|(?<!\|)\|(?!\|)|(?<!&)&(?!&)/;
const REDIRECT = /(?<!\d)\d*>&\d*-?|&>/g;
const CONDITION = /^[\s({]*((then|do|else)\s+)?(!|if|elif|while|until)\s/;
const PIPED_GROUP = /(^|[;\n])\s*(\}|\)|done|fi|esac)[^;\n]*[|&]/;
const SHELL_SCRIPT = /\.(sh|bash|zsh)$/;
const CHECK_SCRIPT = /\b(test|check|lint|typecheck)\b/;
const EVAL_SCRIPT = /^[^/]*\b(evaluate|evals?)\b/;
const PACKAGE_MANAGER = /\b(pnpm|npm|yarn|bun|npx)$/;
const VALUE_FLAG = /^(-F|-C|-w|--filter|--dir|--cwd|--prefix|--workspace)$/;
const READ_ONLY = /^\s*(grep|rg|cat|sed|awk|head|tail|ls|echo|printf|git|gh|find|wc|diff|jq)\b/;
const UNCLEAR = /\b(exit|code) [1-9]|\b[1-9]\d* (failed|errors?)\b|\u2716|\bERR!|FAIL\b/;

const pathOf = (path, folder = cwd) => resolve(folder, path.replace(/^~/, homedir()));

const scriptText = (path) => {
  try {
    const file = pathOf(path);
    return /node_modules|\/plugins\/cache\//.test(file) || statSync(file).size > 200_000 ? "" : readFileSync(file, "utf8");
  } catch {
    return "";
  }
};

const withoutDocuments = (text) => {
  const rows = text.split("\n");
  const lastRow = new Map(rows.map((row, index) => [row.trim(), index]));
  let end;
  return rows
    .filter((row, index) => {
      if (end !== undefined) {
        if (row.trim() === end) end = undefined;
        return false;
      }
      const word = /<<-?\s*['"]?(\w+)/.exec(row)?.[1];
      if (lastRow.get(word) > index) end = word;
      return true;
    })
    .join("\n");
};

const linesOf = (text) =>
  withoutDocuments(text)
    .split(/&&|\|\||[;\n|]/)
    .filter((line) => !READ_ONLY.test(line));

const scriptsNamed = (line) => line.split(/[\s"'=()]+/).filter((word) => /\.(sh|bash|zsh|mjs|js|py)$/.test(word));

const linesWithScripts = (text, depth = 0) =>
  linesOf(text).flatMap((line) => [line, ...(depth < 2 ? scriptsNamed(line) : []).flatMap((path) => linesWithScripts(scriptText(path), depth + 1))]);

const withoutLint = (text) => {
  const rest = text.replace(HARMLESS_END, "");
  if (PASSES_ON.test(rest)) return text;
  const steps = rest.split(/&&|\|\||[;\n]/).filter((step) => step.trim() && !LINT.test(step));
  return steps.every((step) => FILE_STEP.test(step)) ? "" : steps.join("\n");
};

const programOf = (line) => {
  const words = line
    .replace(/=("[^"]*"|'[^']*')/g, "=x")
    .replace(/\$\(|[()`<>]/g, " ")
    .trim()
    .split(/\s+/)
    .map((word) => word.replace(/^["'\\]+|["']+$/g, ""));
  let runner = "";
  for (let index = 0; index < words.length; index += 1) {
    const word = words[index];
    const name = word.split("/").pop().replace(/(?!^)@.*$/, "");
    if (SHELL_WORD.test(word)) continue;
    if (runner === "dotenv" && word === "-e") index += 1;
    else if (runner && (RUNNER_VALUE_FLAG.test(word) || (VALUE_FLAG.test(word) && !(runner === "pnpm" && word === "-w")))) index += 1;
    else if (runner && RUNNER_WORD.test(word)) continue;
    else if (RUNNER.test(name)) runner = name;
    else return [name, ...words.slice(index + 1)];
  }
  return [""];
};

const foldersOf = (text) => {
  const targets = [
    ...text.matchAll(/(?:^|[;&|(\n])[ \t]*cd\s+("[^"]*"|'[^']*'|[^\s;&|)]+)|\s(?:-C|--dir|--cwd|--prefix)[= ]("[^"]*"|'[^']*'|[^\s;&|)]+)/g),
  ].map((match) => (match[1] ?? match[2]).replace(/^["']|["']$/g, ""));
  return targets.some((target) => /[$`*]/.test(target)) ? undefined : [cwd, ...targets.map((target) => pathOf(target))];
};

const contentOf = (folder) => {
  const temporary = mkdtempSync(join(tmpdir(), "sdlc-spend-"));
  try {
    const git = (args, env = {}) =>
      execFileSync("git", args, { cwd: folder, encoding: "utf8", env: { ...process.env, ...env }, maxBuffer: 1e8, timeout: 5000, stdio: ["ignore", "pipe", "ignore"] }).trim();
    const root = git(["rev-parse", "--show-toplevel"]);
    const env = {
      GIT_ALTERNATE_OBJECT_DIRECTORIES: resolve(folder, git(["rev-parse", "--git-path", "objects"])),
      GIT_INDEX_FILE: join(temporary, "index"),
      GIT_OBJECT_DIRECTORY: join(temporary, "objects"),
    };
    mkdirSync(env.GIT_OBJECT_DIRECTORY);
    copyFileSync(resolve(folder, git(["rev-parse", "--git-path", "index"])), env.GIT_INDEX_FILE);
    const settings = git(["-C", root, "ls-files", "-o", "-i", "--exclude-standard", "--directory", "--", ":(glob)**/.env*"])
      .split("\n")
      .filter(Boolean)
      .map((path) => `${path} ${statSync(join(root, path)).size} ${statSync(join(root, path)).mtimeMs}`);
    git(["-C", root, "add", "-A"], env);
    return [root, git(["-C", root, "write-tree"], env), ...settings];
  } finally {
    rmSync(temporary, { force: true, recursive: true });
  }
};

const contentKey = () => {
  try {
    const folders = foldersOf(command);
    return (
      folders &&
      createHash("sha256")
        .update(
          [command.trim(), ...lines, ...[...new Set(folders.map((folder) => realpathSync(folder)))].flatMap((folder) => [folder, ...contentOf(folder)])].join("\0"),
        )
        .digest("hex")
    );
  } catch {
    return undefined;
  }
};

const recordFile = () =>
  join(execFileSync("git", ["rev-parse", "--absolute-git-dir"], { cwd, encoding: "utf8" }).trim(), "sdlc-passed-runs");
const readRecord = (file) => (existsSync(file) ? readFileSync(file, "utf8").split("\n").filter(Boolean) : []);

const answer = (permissionDecision, permissionDecisionReason) => {
  console.log(JSON.stringify({ hookSpecificOutput: { hookEventName: "PreToolUse", permissionDecision, permissionDecisionReason } }));
  process.exit(0);
};

const scriptsOf = (line) => {
  const words = line.trim().split(/\s+/);
  let isAfterManager = false;
  return words.filter((word, index) => {
    const isScript = isAfterManager && !/^(-.*|run|exec|dlx)$/.test(word) && !VALUE_FLAG.test(words[index - 1]);
    isAfterManager = PACKAGE_MANAGER.test(word) || (isAfterManager && !isScript);
    return isScript;
  });
};

const isPaidLine = (line) => PAID.test(line) || scriptsOf(line).some((script) => EVAL_SCRIPT.test(script));
const hasCheckScript = (line) => scriptsOf(line).some((script) => CHECK_SCRIPT.test(script));
const mentionsCheck = (line) => CHECK_TOOL.test(line) || hasCheckScript(line);
const isCheckLine = (line) => {
  const [program, ...rest] = programOf(line);
  const tool = program.replace(/\.[cm]?js$/, "");
  const isToolCheck =
    /^(vitest|jest|pytest|eslint)$/.test(tool) ||
    (/^(playwright|go|cargo)$/.test(tool) && rest[0] === "test") ||
    (/^(vue-)?tsc$/.test(tool) && rest.some((word) => /^--noEmit$/i.test(word)));
  return hasCheckScript(line) || (isToolCheck && !rest.some((word) => /^--(version|help)$/.test(word)));
};

const isPaid = [...linesOf(command), ...linesWithScripts(withoutLint(command))].some(isPaidLine);
const lines = linesWithScripts(command);
const isCheck = lines.some(isCheckLine);

const partsOf = (text) => text.replace(REDIRECT, ">").replace(/(?<![;\s])[;\s]+$/, "").split(/(&&|\|\||[;\n|&])/);
const isMentioned = (part) => linesWithScripts(part).some(mentionsCheck);
const hidesCheck = (part) => (CONDITION.test(part) && isMentioned(part)) || part.split(/\$\(|`/).slice(1).some(isMentioned);

const scriptKeepsExitCode = (text, isRunByFirstLine) => {
  const body = withoutDocuments(text)
    .replace(/\\\n|^[ \t]*#.*$/gm, " ")
    .replace(/(&&|\|\||\|)\s*\n/g, "$1");
  const parts = partsOf(body);
  const isRelaxed = /\bset\s+\+([a-zA-Z]*e|o\s+(errexit|pipefail))/.test(body);
  let stopsOnError = !isRelaxed && isRunByFirstLine && /^#!.*\s-[a-zA-Z]*e/.test(text);
  let failsInPipe = false;
  return parts.every((part, index) => {
    if (index % 2) return true;
    const flags = isRelaxed ? "" : (/^set((\s+-[a-zA-Z]+(\s+(errexit|nounset|pipefail))?)+)\s*$/.exec(part)?.[1] ?? "");
    stopsOnError ||= /-[a-zA-Z]*e|errexit/.test(flags);
    failsInPipe ||= /pipefail/.test(flags);
    if (!isMentioned(part)) return true;
    let end = index + 1;
    if (parts[end] === "|" && !(stopsOnError && failsInPipe)) return false;
    while (parts[end] === "|") end += 2;
    const isLast = parts.slice(end).every((next, offset) => offset % 2 === 1 || next === "&&");
    const isStopped = stopsOnError && /^[;\n]$/.test(parts[end]) && !PIPED_GROUP.test(body);
    return !hidesCheck(part) && (isLast || isStopped);
  });
};

const scriptsKeepExitCode = (text, depth = 0) =>
  depth >= 2 ||
  linesOf(text).every((line) =>
    scriptsNamed(line).every((path) => {
      const script = scriptText(path);
      const isRun = SHELL_SCRIPT.test(path) || programOf(line)[0] === path.split("/").pop();
      const isRunByFirstLine = line.replace(/^\s*(\w+=\S*\s+)*/, "").startsWith(path);
      const isKept = !isRun || !linesWithScripts(script, depth + 1).some(mentionsCheck) || scriptKeepsExitCode(script, isRunByFirstLine);
      return isKept && scriptsKeepExitCode(script, depth + 1);
    }),
  );

const keepsExitCode = (text) => {
  const parts = partsOf(withoutDocuments(text));
  const first = parts.findIndex((part, index) => index % 2 === 0 && isMentioned(part));
  return (
    first < 0 ||
    (!parts.some((part, index) => index % 2 === 0 && hidesCheck(part)) &&
      parts.slice(first + 1).every((part, index) => index % 2 === 1 || part === "&&") &&
      scriptsKeepExitCode(text))
  );
};

if (input.hook_event_name === "PreToolUse") {
  if (isPaid) {
    answer(
      "ask",
      "The sdlc plugin hook asks before a command that can cost money. Approve it only when the agent or plan.md names the key, the number of calls, and the highest cost. When you did not see those facts, deny it.",
    );
  }
  const key = isCheck && contentKey();
  const passed = key && readRecord(recordFile()).find((line) => line.startsWith(key));
  if (passed) {
    answer(
      "deny",
      `The sdlc plugin hook blocked this command.\nProblem: The same command passed on the same code at ${passed.slice(key.length + 1)}, so the result cannot change.\nFix: Use that result. Run a check again only after a file that it reads changed.\nRetry: Do not run it with another command or script.`,
    );
  }
} else if (isCheck && !isPaid) {
  const response = input.tool_response ?? {};
  const isUnclear =
    input.tool_input.run_in_background ||
    response.backgroundTaskId ||
    response.interrupted ||
    UNCLEAR.test(`${response.stdout ?? ""}${response.stderr ?? ""}`) ||
    !keepsExitCode(command);
  const key = !isUnclear && contentKey();
  if (key) {
    const file = recordFile();
    writeFileSync(file, `${[...readRecord(file), `${key} ${new Date().toISOString()}`].slice(-200).join("\n")}\n`);
  }
}
