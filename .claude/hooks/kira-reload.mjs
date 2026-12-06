import { spawn } from 'node:child_process';
import { readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');

export function createReloadHook({
  root = ROOT,
  run = args => spawn(process.execPath, args, {
    cwd: root, stdio: 'ignore', windowsHide: true, timeout: 65000,
  }),
} = {}) {
  const driver = path.join(root, '.claude/skills/run-kira/driver.mjs');

  return function handle(payload) {
    // 子代理不控制主会话中的应用；只响应成功完成的文件编辑。
    if (!payload.session_id || payload.agent_id || payload.hook_event_name !== 'PostToolUse' ||
        !['Edit', 'Write'].includes(payload.tool_name)) return;
    const file = payload.tool_input?.file_path;
    if (typeof file !== 'string' || !file) return;
    const relative = path.relative(root, path.resolve(payload.cwd || root, file));
    if (!relative || relative === '..' || relative.startsWith(`..${path.sep}`) ||
        path.isAbsolute(relative) || !/\.dart$/i.test(relative)) return;

    // CC 在后台执行此 hook；只发送 r，不等待热重载结果、不冷启动、不重试。
    const child = run([driver, 'send', 'r', '--yes']);
    child.once('error', error => console.error(error.stack || error));
  };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const payload = JSON.parse(readFileSync(0, 'utf8'));
    createReloadHook()(payload);
  } catch (error) {
    console.error(error.stack || error);
    process.exitCode = 1;
  }
}
