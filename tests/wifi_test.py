#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Exercise the AX201 helper with simulated system commands, using only temporary files."""
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
SCRIPT = HERE.parent / "extras" / "WiFi.command"
FIXTURE = HERE / "wifi_macos_fixture.sh"
# Each row specifies the setup, CLI option, input, exit code, actions and a required message.
CYCLE = "power-off power-on"
CASES = [
    ('success', '', '\n', 0, CYCLE, '结果 A'),
    ('failure', '', '\n\n', 0, CYCLE, '结果 E'),
    ('active', '', '\n', 0, '', '结果 A'),
    ('noip', '', '\n', 0, '', '结果 B'),
    ('ipv6', '', '\n', 0, '', '跳过无线重启'),
    ('ipv4', '', '\n', 0, '', '跳过无线重启'),
    ('unclear', '', '\n', 0, '', '跳过无线重启'),
    ('cancel', '', 'N\n\n', 0, '', '已跳过重启'),
    ('eof', '', '', 0, '', '已跳过重启'),
    ('only', '--check', '', 0, '', 'service=ethernet'),
    ('oldbeacons', '--check', '', 0, '', '结果 F'),
    ('empty', '--check', '', 0, '', '结果 G'),
    ('nolog', '--check', '', 0, '', '结果 H'),
    ('old', '', '', 3, '', '停止自动操作'),
    ('unknown', '', '', 3, '', '停止自动操作'),
    ('mix', '', '', 3, '', '停止自动操作'),
    ('iocheck', '', '\n\n', 0, CYCLE, 'beacons=134'),
    ('other', '', '', 3, '', '停止自动操作'),
    ('root', '', '', 2, '', '整条命令'),
    ('wrongbuild', '', '', 3, '', '版本'),
    ('chinese', '', '\n\n', 0, CYCLE, 'beacons=134'),
    ('initiallyoff', '', '', 3, '', '结果 C'),
    ('nopower', '', '', 3, '', '手动打开'),
    ('noperm', '', '\n\n\n', 0, 'power-off', '手动关闭'),
    ('interrupt', '', '\n', 130, CYCLE, '稍等片刻'),
    ('retryon', '', '\n\n', 0, CYCLE + ' power-on', 'beacons=134'),
    ('stuck', '', '\n', 4, CYCLE + ' power-on power-on', '手动打开'),
    ('locationok', '', '\nY\nL\n\n', 0, CYCLE + ' new switch', 'service=wifi'),
    ('locationcancel', '--location', '\n', 0, '', '未切换网络位置'),
    ('locationfail', '--location', 'L\n\n\n', 0, 'new switch restore', '已切回原网络位置'),
    ('locationback', '--location', 'L\nR\n', 0, 'new switch restore', '已切回原网络位置'),
    ('locationkeep', '--location', 'L\n\nK\n', 0, 'new switch', '保留测试位置'),
    ('autonew', '--location', 'L\nR\n', 0, 'new restore', '已切回原网络位置'),
    ('createfail', '--location', 'L\n', 4, 'new', '创建未完成'),
    ('switchfail', '--location', 'L\n', 4, 'new switch', '未完成切换'),
    ('badsvc', '--location', 'L\n', 4, 'new switch restore', '未确认生成 Wi-Fi 服务'),
    ('alreadywifi', '--location', 'L\n', 0, '', '当前已有无线服务'),
    ('unksvc', '--location', 'L\n', 3, '', '无法核实服务类型'),
    ('locagain', '--location', 'L\n', 3, '', '先前的位置记录'),
    ('restore', '--restore', 'R\n', 0, 'restore', '已切回原网络位置'),
    ('cancelrestore', '--restore', '\n', 0, '', '切回原网络位置会短暂'),
    ('badfile', '--restore', 'R\n', 3, '', '记录不完整'),
    ('wrongrestore', '--restore', 'R\n', 3, '', '其他网络位置'),
    ('alreadyrestored', '--restore', 'R\n', 0, '', '当前已经在原网络位置'),
    ('locinterrupt', '--location', 'L\n', 130, 'new switch restore', '已确认在原位置'),
    ('restoreabsent', '--restore', 'R\n', 3, '', '未找到本工具'),
]
# Source the real script only after confirming that every macOS-facing command is mocked.
WRAPPER = """
set -u
source ../fixture.sh || exit 99
for name in id uname sw_vers date kmutil ioreg ifconfig ipconfig networksetup scutil scselect sudo log sleep
do
    [ "$(type -t "$name")" = function ] || exit 99
done
source ../WiFi.command
"""


def bash_path():
    if os.name == "nt" and shutil.which("git"):
        candidate = Path(shutil.which("git")).resolve().parents[1] / "bin" / "bash.exe"
        if candidate.is_file():
            return str(candidate)
    return shutil.which("bash") or "bash"


def run_case(root, row):
    name, option, answers, expected_status, expected_actions, required = row
    work = root / name
    data = work / "AX201-WiFi"
    data.mkdir(parents=True)
    (work / ".fixture").touch()
    args = [bash_path(), "--noprofile", "--norc", "../run.sh"]
    if option:
        args.append(option)
    env = {k: v for k, v in os.environ.items() if k not in ("BASH_ENV", "ENV", "CDPATH")}
    env["CASE"] = name
    process = subprocess.run(args, input=answers.encode(), capture_output=True, cwd=work,
                             env=env, timeout=90)
    output = process.stdout.decode("utf-8", "replace")
    history = work / "changes"
    actions = " ".join(history.read_text("utf-8").splitlines()) if history.exists() else ""
    report = "\n".join(p.read_text("utf-8") for p in data.glob("Report-*"))
    problems = []
    if process.returncode != expected_status:
        problems.append(f"exit {process.returncode}, wanted {expected_status}")
    if actions != expected_actions:
        problems.append(f"actions {actions!r}, wanted {expected_actions!r}")
    if required not in output:
        problems.append("missing " + required)
    if process.stderr:
        problems.append("stderr " + process.stderr.decode("utf-8", "replace")[:180])
    markers = ("SECRET-", "192.0.2.44", "PRIVATE-", "02:00:00:00:00:01",
               "11111111-", "22222222-", "2001:db8:", "ABCDEFAB-")
    if any(value in output + report for value in markers):
        problems.append("unexpected identifier in report or terminal output")
    if (work / "off").exists() and name != "stuck":
        problems.append("radio left off")
    if name in ("success", "only", "failure") and not (
            "post_alive=" in report and "scan_err_lines=1" in report):
        problems.append("missing counters")
    restored = ("restore", "badsvc", "locationback", "locationfail", "autonew", "alreadyrestored")
    if name in restored and (data / "location-before").exists():
        problems.append("stale recovery record")
    return [f"{name}: {message}" for message in problems]


def main():
    code = SCRIPT.read_bytes()
    if not code.startswith(b"#!/bin/bash\n") or b"\r" in code:
        raise ValueError("Expected UTF-8, LF and a Bash shebang")
    for text in (b"networksetup -removenetworkservice", b"setairportnetwork", b"efiboot", b"nvram"):
        if text in code.lower():
            raise ValueError("Unexpected operation in the Wi-Fi helper")
    with tempfile.TemporaryDirectory(prefix="tahoe wifi ") as path:
        root = Path(path)
        (root / "WiFi.command").write_bytes(code)
        (root / "fixture.sh").write_bytes(FIXTURE.read_bytes())
        (root / "run.sh").write_bytes(WRAPPER.encode())
        for file in ("WiFi.command", "fixture.sh", "run.sh"):
            subprocess.run([bash_path(), "--noprofile", "--norc", "-n", file],
                           cwd=root, check=True)
        with ThreadPoolExecutor(max_workers=5) as pool:
            results = list(pool.map(lambda row: run_case(root, row), CASES))
    failures = [problem for row in results for problem in row]
    if failures:
        raise SystemExit("\n".join(failures))
    print(f"PASS {len(CASES)} simulated Wi-Fi cases, including rollback and output privacy")


if __name__ == "__main__":
    main()
