import { readFileSync, mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';

const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');

const requiredMarkers = [
  'http-equiv="Content-Security-Policy"',
  'name="referrer" content="strict-origin-when-cross-origin"',
  '@supabase/supabase-js@2.121.0/+esm'
];
for (const marker of requiredMarkers) {
  if (!html.includes(marker)) {
    throw new Error(`Missing security marker in index.html: ${marker}`);
  }
}
if (/@supabase\\/supabase-js@2\\/\\+esm/.test(html)) {
  throw new Error('The Supabase JavaScript dependency must use an exact version.');
}
if (/sb_secret_[A-Za-z0-9_-]+|SUPABASE_SERVICE_ROLE_KEY/i.test(html)) {
  throw new Error('A server-only Supabase secret must never appear in browser code.');
}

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
    console.log(`Security markers OK; JavaScript syntax OK: checked ${blocks.length} inline block(s).`);
  }
} finally {
  rmSync(tempDir, { recursive: true, force: true });
}
