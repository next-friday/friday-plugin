#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

async function main(): Promise<void> {
  const mode = process.argv[2];
  if (mode !== 'write' && mode !== 'bash' && mode !== 'mcp' && mode !== 'session-start') {
    process.stderr.write('Usage: run.ts <write|bash|mcp|session-start>\n');
    process.exit(2);
  }

  const rawBuf = fs.readFileSync(0);
  const here = path.dirname(fileURLToPath(import.meta.url));
  const forceTs = process.env.SDLC_HOOK_ENGINE === 'ts';

  if (process.platform !== 'win32' && !forceTs) {
    const bin = mode === 'bash' ? 'bash' : 'sh';
    const script = path.join(here, `${mode}.sh`);
    const res = spawnSync(bin, [script], {
      input: rawBuf,
      stdio: ['pipe', 'inherit', 'inherit'],
      env: process.env
    });
    if (!res.error) {
      process.exit(res.status === null ? 2 : res.status);
    }
  }

  const { runWrite, runBash, runMcp, runSessionStart } = await import('./hook-engine.ts');
  const raw = rawBuf.toString('utf8');
  const code = mode === 'write' ? runWrite(raw) : mode === 'bash' ? runBash(raw) : mode === 'mcp' ? runMcp(raw) : runSessionStart(raw);
  process.exit(code);
}

main().catch((err: unknown) => {
  process.stderr.write(`The sdlc plugin hook failed unexpectedly: ${err instanceof Error ? err.message : String(err)}\n`);
  process.exit(2);
});
