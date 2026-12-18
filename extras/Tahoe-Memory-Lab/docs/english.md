# Tahoe Memory Lab

A local macOS memory sampler with a single optional, system-wide cache notification. The memory-only mode leaves desktop effects, widgets, windows and login items untouched. It makes no requests to quit apps.

## Memory-only mode

Extract the full [release](https://github.com/superman2003/tahoe-memory-lab/releases/latest). Run `/bin/bash Lean.command --save` from that folder on macOS. Use a regular account. Leave WeChat, QQ and ChatGPT open if you want to check the three-app goal.

After a baseline sample, the program checks memory pressure and swap-outs. If every estimate is already below 40%, data is missing, pressure is not normal or swap-outs change, it skips the request. Otherwise you may explicitly approve one three-second **simulated system-wide warning**. Return cancels. macOS requests authorisation for the fixed command `/usr/bin/memory_pressure -S -l warn -s 3` only. Do not run the script with sudo or omit the uppercase -S. Wait for the command to finish.

Applications may release reconstructible data or reload content. Skip this during calls, screen sharing, downloads or important work. No memory is allocated to force a shortage. There is no background agent and no repeat loop.

Keep the workload unchanged. A is the baseline, B starts after the settling period and C checks for a rebound after a further minute. The default run takes about three minutes. The tool compares samples while ignoring variations smaller than 64 MiB or the baseline range, whichever is larger. It cannot promise a reduction. The 40% goal is assessed from the last window only if all three main processes are continuously observed, real pressure stays normal and no new swap-outs are detected.

## Other commands

- `/bin/bash start.command --once` reads a snapshot. `--watch` monitors a longer period.
- `--compare` waits between two runs so you can change a single workload.
- `--focus` is separate. It can request that you quit other supported apps, one confirmation at a time. Save your work first.
- `Restore.command` restores backed-up v1.1 preferences if present.
- `WindowsReference.ps1` samples seven times, recording system totals and the fixed groups WeChat, QQ, ChatGPT and DWM in two ignored local files for dual-boot comparisons. Run a seven-sample watch from the same folder on macOS to compare process-family working sets against RSS. Both can count shared pages more than once. Private working sets are reported separately. These are estimates, not additive components of the system difference.

Saved reports go to a new folder on the desktop. They contain fixed categories, relative times, OS version, architecture and counters. Desktop sync services may copy them. The [reference system](hardware.md) uses an i5-12600KF, 32 GiB and RTX 5060. Its private EFI and logs are excluded.

Tests use synthetic input, a disposable preference domain and live read-only sampling on macOS. The automated tests never trigger the system warning or close an app.
