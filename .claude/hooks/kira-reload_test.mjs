import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { EventEmitter } from 'node:events';
import { copyFileSync, mkdtempSync, mkdirSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createReloadHook } from './kira-reload.mjs';

function fixture() {
  const root = path.join(tmpdir(), 'kira hook test');
  const calls = [];
  const children = [];
  const handle = createReloadHook({ root, run: args => {
    calls.push(args);
    const child = new EventEmitter();
    children.push(child);
    return child;
  } });
  const invoke = extra => handle({
    session_id: 'test-session', cwd: root, hook_event_name: 'PostToolUse',
    tool_name: 'Edit', tool_input: { file_path: path.join(root, 'lib/main.dart') },
    ...extra,
  });
  const edit = (file = 'lib/main.dart', extra = {}) => invoke({
    tool_input: { file_path: path.join(root, file) }, ...extra,
  });
  return { root, calls, children, invoke, edit };
}

test('hook configuration runs in the background without rewaking the model', () => {
  const settings = JSON.parse(readFileSync(new URL('../settings.json', import.meta.url), 'utf8'));
  const hooks = settings.hooks.PostToolUse.find(entry => entry.matcher === 'Edit|Write').hooks;
  const hook = hooks.find(entry => entry.command.includes('kira-reload.mjs'));
  assert.equal(hook.type, 'command');
  assert.equal(hook.async, true);
  assert.notEqual(hook.asyncRewake, true);
});

test('each successful Dart edit only sends the reload key without checking results', () => {
  const f = fixture();
  for (const file of ['lib/main.dart', 'test/widget_test.dart', 'scripts/tool.dart', 'main.dart']) {
    assert.equal(f.edit(file), undefined);
  }
  assert.deepEqual(f.calls.map(args => args.slice(1)), Array(4).fill(['send', 'r', '--yes']));
});

test('ten edits return before any child completes and do not subscribe to results', () => {
  const f = fixture();
  for (let i = 0; i < 10; i++) assert.equal(f.edit(), undefined);
  assert.equal(f.calls.length, 10);
  for (const child of f.children) {
    assert.equal(child.listenerCount('exit'), 0);
    assert.equal(child.listenerCount('close'), 0);
    child.emit('close', 2);
  }
  assert.equal(f.calls.length, 10);
});

test('Write and repeated edits of the same file each trigger once', () => {
  const f = fixture();
  f.edit('lib/main.dart', { tool_name: 'Write' });
  f.edit();
  f.edit();
  assert.equal(f.calls.length, 3);
});

test('non-Dart files and paths outside this project never invoke the driver', () => {
  const f = fixture();
  for (const file of ['lib/app_zh.arb', 'docs/novel.md', 'pubspec.yaml', 'lib/main.dart.bak',
    '../other/main.dart', '../kira hook test-other/main.dart', '../main.dart', '.']) {
    assert.equal(f.edit(file), undefined);
  }
  assert.equal(f.calls.length, 0);
});

test('relative paths use the event working directory', () => {
  const f = fixture();
  assert.equal(f.invoke({ cwd: path.join(f.root, 'test'), tool_input: { file_path: 'widget_test.dart' } }), undefined);
  assert.equal(f.calls.length, 1);
});

test('Dart paths with spaces and uppercase extensions are supported', () => {
  const f = fixture();
  assert.equal(f.edit('lib/space name.DART'), undefined);
  assert.equal(f.calls.length, 1);
});

test('failed tools, Bash analysis and Stop never trigger', () => {
  const f = fixture();
  for (const hook_event_name of ['PreToolUse', 'PostToolUseFailure', 'Stop', 'SubagentStop']) {
    assert.equal(f.invoke({ hook_event_name }), undefined);
  }
  for (const tool_name of ['Bash', 'Read', 'NotebookEdit']) {
    assert.equal(f.invoke({ tool_name }), undefined);
  }
  assert.equal(f.calls.length, 0);
});

test('subagents and incomplete inputs never trigger', () => {
  const f = fixture();
  for (const extra of [{ agent_id: 'subagent' }, { session_id: '' },
    { tool_input: {} }, { tool_input: { file_path: null } }, { tool_input: { file_path: 42 } }]) {
    assert.equal(f.invoke(extra), undefined);
  }
  assert.equal(f.calls.length, 0);
});

test('background work does not postpone a main-thread edit', () => {
  const f = fixture();
  assert.equal(f.edit('lib/main.dart', { background_tasks: [{ id: 'task' }] }), undefined);
  assert.equal(f.calls.length, 1);
});

test('spawn errors retain diagnostics without feedback or retrying', t => {
  const f = fixture();
  const error = new Error('spawn ENOENT');
  const log = t.mock.method(console, 'error', () => {});
  assert.equal(f.edit(), undefined);
  f.children[0].emit('error', error);
  assert.equal(log.mock.calls[0].arguments[0], error.stack);
  assert.equal(f.calls.length, 1);
});

test('CLI sends one key and ignores driver output and failure status', t => {
  const root = mkdtempSync(path.join(tmpdir(), 'kira-hook-cli-'));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const hookDir = path.join(root, '.claude/hooks');
  const driverDir = path.join(root, '.claude/skills/run-kira');
  mkdirSync(hookDir, { recursive: true });
  mkdirSync(driverDir, { recursive: true });
  const hook = path.join(hookDir, 'kira-reload.mjs');
  copyFileSync(new URL('./kira-reload.mjs', import.meta.url), hook);
  writeFileSync(path.join(driverDir, 'driver.mjs'), `
    import { appendFileSync } from 'node:fs';
    appendFileSync('calls.jsonl', JSON.stringify(process.argv.slice(2)) + '\\n');
    console.log('Reloaded 1 library.');
    console.error('Error: fake compile failed');
    process.exitCode = Number(process.env.KIRA_HOOK_TEST_STATUS);
  `);
  for (const status of ['0', '1', '2']) {
    writeFileSync(path.join(root, 'calls.jsonl'), '');
    const result = spawnSync(process.execPath, [hook], {
      cwd: root, encoding: 'utf8', timeout: 10000,
      env: { ...process.env, KIRA_HOOK_TEST_STATUS: status },
      input: JSON.stringify({ session_id: 'cli-test', hook_event_name: 'PostToolUse',
        tool_name: 'Write', cwd: root, tool_input: { file_path: 'test/new_test.dart' } }),
    });
    assert.equal(result.status, 0, result.stderr || result.error?.message);
    assert.equal(result.stdout, '');
    assert.equal(result.stderr, '');
    const calls = readFileSync(path.join(root, 'calls.jsonl'), 'utf8').trim().split('\n').map(line => JSON.parse(line));
    assert.deepEqual(calls, [['send', 'r', '--yes']]);
  }
});
