<img src="Icon/KeepAwake.png" width="128" alt="KeepAwake icon: a can with wings and a bolt">

# KeepAwake

Keeps your MacBook awake, even with the lid closed, until your AI has finished its work.

## Use

The winged can in the menu bar shows the state: full while it keeps your Mac awake, empty when your Mac may sleep, and with an exclamation mark when something needs your attention. Its menu sets when to keep the Mac awake:

- **Until All AI Sessions Are Done**: your Mac stays awake while an AI works, then sleeps as usual. It starts again with the next session.
- **Always**
- **Never**

**Quit** restores normal sleep. To put the Mac to sleep while an AI is working, choose **Never**, then close the lid.

The first line of the menu always says why your Mac stays awake or can sleep, for example "Awake: Claude is working" or "Awake for 9 more min: Claude was active 6 min ago".

## How "Until All AI Sessions Are Done" works

1. While an AI works, it saves its session in a folder on your Mac.
2. KeepAwake looks at the time of the last save of every known AI. It never reads the session.
3. While at least one AI saved something in the last 15 minutes, your Mac stays awake, even with the lid closed.
4. After 15 minutes without any save, all sessions count as done and your Mac can sleep.

Example: three sessions finish at 2:00, 2:20 and 3:00. Your Mac stays awake until 3:15.

A session that waits more than 15 minutes for your answer counts as done. So does an AI that runs one command for more than 15 minutes without saving anything. Choose **Always** for such a task.

**How It Works** in the menu shows this explanation.

## Known AIs

Claude, Codex, Gemini, Antigravity, Cursor, Copilot, Goose, Droid and OpenCode. The list is in `Sources/Agents.swift`.

Start any other AI under the macOS command `caffeinate`:

```sh
caffeinate -i my-command
```

An AI that starts while the Mac sleeps with its lid closed does not wake it.

## What happens by itself

- When you close the lid, the display goes dark and the session locks. With an external display, nothing changes.
- At 10% battery, normal sleep returns. KeepAwake resumes at 14% or on AC power, with the lid open.
- If the closed Mac stays hot for 30 seconds (40°C, or a macOS thermal warning), it goes to sleep. KeepAwake resumes when you open it.
- If KeepAwake crashes, normal sleep returns.

## Before you install

- **Never put a closed Mac in a bag while KeepAwake is on.** It keeps running and it heats up. The heat limit above is a safety net, not a guarantee: on some Macs the battery temperature cannot be read, and only the macOS warning is left.
- KeepAwake adds a `sudo` rule for your account. The rule allows two commands without a password, and nothing else: `/usr/bin/pmset -a disablesleep 1` and `/usr/bin/pmset -a disablesleep 0`. Any program that runs under your account can use them too. See `Sources/Permission.swift`.
- It calls private macOS functions to dim the display and to lock the session. A macOS update can break them. `Tests/test.sh` checks that they are still there.
- It sends nothing over the network and has no dependencies.
- It was tested on one MacBook, with macOS 27.2. Only Claude was checked in real use. The other AIs were checked with simulated session files.

## Install

You need a MacBook with Apple silicon, macOS 26 or later, and the Xcode command line tools (`xcode-select --install`). You build the app yourself:

```sh
./Tests/test.sh
./build.sh
ditto build/KeepAwake.app /Applications/KeepAwake.app
open /Applications/KeepAwake.app
```

On first launch, macOS asks for the administrator password to add the `sudo` rule. KeepAwake then opens at every login.

## Uninstall

Open the menu, hold the Option key, then choose **Uninstall…** This removes the permission, the login item, the settings and the app.

If the app is already gone:

```sh
sudo pmset -a disablesleep 0
sudo rm -f "/etc/sudoers.d/sleepless-$(id -u)"
```

## Check

`Tests/test.sh` runs every check without changing the sleep setting. The log shows what the app did. Internal identifiers keep the first name of the app, `sleepless`:

```sh
/usr/bin/log show --last 1h --predicate 'subsystem == "local.sleepless"'
```

## License

MIT. KeepAwake reuses code from [Awake](https://github.com/Illyism/awake) and [Agent No Sleep](https://github.com/mvanhorn/agent-no-sleep), both under MIT: see `NOTICES`.
