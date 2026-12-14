import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

test('DPAPI funciona sin el modulo PowerShell Security', { skip: process.platform !== 'win32' }, () => {
  const output = execFileSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', fileURLToPath(new URL('./credentials.test.ps1', import.meta.url))], { encoding: 'utf8', timeout: 15000 });
  assert.match(output, /DPAPI_TEST_OK/);
});
