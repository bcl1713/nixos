#!/usr/bin/env python3
"""Conservative Hyprland 0.57 logout gate for a configured Electron app path."""
import json
import os
import re
import subprocess
import sys
import time


def matches_cmdline(raw, app):
    args = raw.rstrip(b'\0').split(b'\0')
    # Electron can rewrite the browser title into one space-separated argument.
    return args[-1] == os.fsencode(app) or b' '.join(args).endswith(b' ' + os.fsencode(app))


def scan(app):
    result = []
    for name in os.listdir('/proc'):
        if not name.isdecimal() or int(name) == os.getpid():
            continue
        try:
            proc = '/proc/' + name
            if os.stat(proc).st_uid != os.getuid():
                continue
            with open(proc + '/cmdline', 'rb') as f:
                raw = f.read()
            if not matches_cmdline(raw, app):
                continue
            executable = os.readlink(proc + '/exe')
        except (FileNotFoundError, ProcessLookupError):
            continue
        if os.path.basename(executable) == 'electron':
            result.append(int(name))
    return sorted(result)


def guard(app, run=subprocess.run, scan=scan, path_ok=os.path.exists,
          sleep=time.sleep, clock=time.monotonic, limit=60):
    deadline = clock() + min(limit, 60)
    def command(*args):
        remaining = deadline - clock()
        if remaining <= 0:
            raise TimeoutError('deadline expired')
        return run(['hyprctl', *args], capture_output=True, text=True,
                   timeout=min(remaining, 5), check=True).stdout
    def clients():
        value = json.loads(command('clients', '-j'))
        if not isinstance(value, list):
            raise ValueError('invalid client list')
        return value
    def window(items, pids):
        matches = [c for c in items if isinstance(c, dict) and isinstance(c.get('class'), str) and c['class'].lower() == 'hermes']
        if len(matches) != 1:
            raise ValueError('expected one Hermes window')
        c = matches[0]
        pid, address, workspace = c.get('pid'), c.get('address'), c.get('workspace')
        if (type(pid) is not int or pid not in pids or not isinstance(address, str)
                or not re.fullmatch(r'0x[0-9a-fA-F]+', address)
                or not isinstance(workspace, dict) or type(workspace.get('id')) is not int
                or workspace['id'] <= 0 or c.get('mapped') is not True
                or c.get('hidden') is not False):
            raise ValueError('window is hidden, ambiguous, or not owned by the configured app')
        return pid, address, workspace['id']
    try:
        if not isinstance(app, str) or not os.path.isabs(app) or not path_ok(app):
            raise ValueError('configure the existing absolute app argument')
        pids = scan(app)
        if not pids:
            if any(isinstance(c, dict) and isinstance(c.get('class'), str)
                   and c['class'].lower() == 'hermes' for c in clients()):
                raise ValueError('Hermes window exists without a matching app process')
            return 0
        if len(pids) != 1:
            raise ValueError('multiple app processes')
        identity = window(clients(), pids)
        pid, address, workspace = identity
        for expr in (f'hl.dsp.focus({{ workspace = "{workspace}" }})',
                     f'hl.dsp.focus({{ window = "address:{address}" }})'):
            if command('dispatch', expr).strip() != 'ok':
                raise ValueError('focus failed')
        pids = scan(app)
        if pids != [pid] or window(clients(), pids) != identity:
            raise ValueError('window or process changed')
        if command('dispatch', f'hl.dsp.window.close({{ window = "address:{address}" }})').strip() != 'ok':
            raise ValueError('close request failed')
        while clock() < deadline:
            if not scan(app):
                return 0
            sleep(min(.25, max(0, deadline - clock())))
        raise TimeoutError('app did not exit before deadline')
    except (OSError, ValueError, TypeError, KeyError, AttributeError,
            subprocess.SubprocessError, TimeoutError) as exc:
        print(f'Logout blocked: {exc}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    if len(sys.argv) != 2:
        print('Usage: prelogout.py /absolute/exact/app-argument', file=sys.stderr)
        sys.exit(1)
    sys.exit(guard(sys.argv[1]))
