import { readFileSync, mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';

const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
const blocks = [...html.matchAll(/<script\\b([^>]*)>([\\s\\S]*?)<\\/script\\s*>/gi)]
  .filter(([, attrs, body]) =>
    !/\\bsrc\\s*=/i.test(attrs) &&
    !/\\btype\\s*=\\s*["'](?:application\\/(?:ld\\+json|json)|importmap)["']/i.test(attrs) &&
    body.trim()
  );

if (blocks.length === 0) {
  throw new Error('No inline JavaScript blocks were found in index.html.');
}

const tempDir = mkdtempSync(join(tmpdir(), 'at-your-table-js-'));
try {
  for (let i = 0; i < blocks.length; i += 1) {
    const file = join(tempDir, `inline-${i + 1}.mjs`);
    writeFileSync(file, blocks[i][2]);
    const result = spawnSync(process.execPath, ['--check', file], { encoding: 'utf8' });
    if (result.status !== 0) {
      process.stderr.write(`JavaScript block ${i + 1} failed syntax validation.\\n`);
      process.stderr.write(result.stderr || result.stdout || '');
      process.exitCode = 1;
      break;
    }
  }
  if (process.exitCode !== 1) {
    console.log(`JavaScript syntax OK: checked ${blocks.length} inline block(s).`);
  }
} finally {
  rmSync(tempDir, { recursive: true, force: true });
}
