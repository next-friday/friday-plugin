#!/usr/bin/env node
import { createHash } from "node:crypto";
import { execFileSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join, resolve } from "node:path";

const input = JSON.parse(readFileSync(0, "utf8"));
const command = input.tool_input?.command ?? "";
const cwd = input.cwd ?? process.cwd();

const PAID =
  /\b(railway|doppler|op|infisical)\s+run\b|\b[A-Z][A-Z0-9_]*_API_KEY\b|generativelanguage\.googleapis|api\.(openai|anthropic)\.com|\bclaude\s+(-p|--print|plugin\s+eval)\b/;
const CHECK_TOOL = /\b(vitest|jest|pytest|playwright test|go test|cargo test|eslint|tsc)\b/;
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

const linesWithScripts = (text, depth = 0) =>
  linesOf(text).flatMap((line) => [
    line,
    ...(depth < 2 ? line.split(/[\s"'=()]+/).filter((word) => /\.(sh|bash|zsh|mjs|js|py)$/.test(word)) : []).flatMap((path) =>
      linesWithScripts(scriptText(path), depth + 1),
    ),
  ]);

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
        .update([command.trim(), ...lines, ...[...new Set(folders)].flatMap(contentOf)].join("\0"))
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
const isCheckLine = (line) => CHECK_TOOL.test(line) || scriptsOf(line).some((script) => CHECK_SCRIPT.test(script));

const lines = linesWithScripts(command);
const isPaid = lines.some(isPaidLine);
const isCheck = lines.some(isCheckLine);

const keepsExitCode = (text) => {
  const parts = withoutDocuments(text)
    .replace(/\d*>&\d*-?|&>/g, ">")
    .replace(/[;\s]+$/, "")
    .split(/(&&|\|\||[;\n|&])/);
  const first = parts.findIndex((part, index) => index % 2 === 0 && linesWithScripts(part).some(isCheckLine));
  return first < 0 || parts.slice(first + 1).every((part, index) => index % 2 === 1 || part === "&&");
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
