<img src="assets/icon.png" width="96" alt="">

# Remote Setup for Claude Code

Start Claude Code sessions on your Windows or Linux computer from your phone. This small program does the setup: it signs you in, creates a work folder and shortcuts, and can start Remote Control when you sign in to your computer.

> Unofficial community project. Not affiliated with or endorsed by Anthropic. "Claude" is a trademark of Anthropic.

## What you need

- Windows 10 or 11, or a Linux system with `bash` and `curl`
- A claude.ai account with a paid plan (API keys do not work with [Remote Control](https://code.claude.com/docs/en/remote-control))
- The Claude app on your phone, signed in to the same account

## Set it up on Windows

1. Download `RemoteSetup.exe` from the [latest release](../../releases/latest), or [build it yourself](#build-it-yourself).
2. Run it. Windows may show a SmartScreen warning, because the file is not signed. To check the download, compare its SHA-256 with the `.sha256` file in the release:
   ```powershell
   Get-FileHash .\RemoteSetup.exe
   ```
3. Follow the questions. When your browser opens, sign in to claude.ai and approve access.

## Set it up on Linux

1. Download `remote-setup.sh` and `remote-setup.sh.sha256` from the [latest release](../../releases/latest).
2. Check the download and run it as your normal user, not as root:
   ```bash
   sha256sum -c remote-setup.sh.sha256
   bash remote-setup.sh
   ```
3. Follow the questions and sign in to claude.ai.

On a server without a desktop, run the start script inside `tmux`, so it keeps going when you disconnect.

## Connect your phone

1. In the Remote Control window, confirm that you trust the folder and want to enable Remote Control.
2. On your phone, open the Claude app, go to **Code** and pick **PC**.

Keep the Remote Control window open; you can minimize it. Closing it disconnects your phone.

## What it changes

| Step | Windows | Linux |
|---|---|---|
| Claude Code | Offers the official installer if `claude` is missing | Same |
| Sign-in | Runs `claude auth login --claudeai`, which opens the official page | Same |
| Folder | `C:\Claude` with `work\`, `CLAUDE.md`, `start-remote.cmd` and an icon | `~/claude-remote` with `work/`, `CLAUDE.md`, `start-remote.sh` and an icon |
| Shortcuts | Desktop and Startup folder | Applications menu, desktop and autostart |
| Look | Orange "Connected" line and the Newsreader font, only in the Remote Control window | Orange "Connected" line, if your terminal supports it |
| Sleep | Can turn off sleep and hibernation while plugged in | Can keep the computer awake only while Remote Control runs |

Shortcuts, look and sleep are optional: the program asks first. Existing files, shortcuts and window settings are never overwritten. Administrator rights are not needed.

Edit `CLAUDE.md` in the folder to change how Claude works there, for example to set the reply language.

## Options

| Option | What it does |
|---|---|
| `--check` | Show the current state, change nothing |
| `--uninstall` | Undo the setup; your work folder is kept |
| `--folder <path>` | Use another folder |
| `--name <name>` | Name shown on your phone |
| `--help` | All options |

If you chose another folder, add the same `--folder` to `--check` and `--uninstall`.

## Security and privacy

- **Your sign-in stays with Claude Code.** This program never asks for, reads or stores passwords, tokens or API keys.
- **It sends nothing anywhere.** There is no telemetry. Only Claude Code and its official installer use the network.
- **Remote sessions can run commands on your computer.** Anyone who can use your claude.ai account could reach them, so protect that account and your phone.
- **Conversations are stored by Anthropic** while Remote Control is connected. See the [Remote Control docs](https://code.claude.com/docs/en/remote-control).
- Before you share logs or screenshots, remove your user name, session links and sign-in links.

## If it does not work

Run the program with `--check` first.

| Problem | Fix |
|---|---|
| The phone says Claude Code is not connected | Open the shortcut on the computer again |
| "You must be logged in" | Run `claude auth login --claudeai`, then open the shortcut again |
| `--check` lists blocking settings | Remove those environment variables if you do not need them |
| It stopped after a network outage | Open the shortcut again |
| Letters overlap in the Windows window | Newsreader is not made for terminals. Right-click the title bar, choose **Properties** and pick another font |

## Build it yourself

Windows needs no SDK. The build uses the C# compiler that comes with Windows.

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
powershell -ExecutionPolicy Bypass -File .\tests\smoke.ps1
```

Linux:

```bash
bash linux/build.sh
bash tests/smoke.sh
```

The tests use a fake `claude` and do not start the real Remote Control. Pushing a tag such as `v1.0.0` makes GitHub Actions build, test and publish a release with both versions.

## Icon and font

The program has its own icon. On Windows, if Claude Desktop is installed, setup also makes a color-swapped version of its icon for your shortcuts. That happens on your PC; Anthropic's artwork is not part of this repository.

`fonts/NewsreaderTerminal-Regular.ttf` is [Newsreader](https://github.com/productiontype/Newsreader) with check marks, lines and QR blocks added by `tools/build-font.py`. The letters are unchanged.

## License

[MIT](LICENSE), except the font, which uses the [SIL Open Font License](fonts/OFL.txt).
