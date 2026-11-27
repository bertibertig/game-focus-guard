# game-focus-guard

Keeps old fullscreen games (DirectDraw / early Direct3D) from dropping back to the desktop right after launch.

## The problem

Some older games switch the monitor to a low fullscreen resolution (e.g. 800×600 or 640×480) at startup.
During that mode switch the game window is briefly inactive, Windows hands the focus to the next window
in the Z-order (often an Explorer window), and the game minimizes itself. Symptoms:

- the monitor goes black, you hear the game's sound, then you are back on the desktop
- it happens only sometimes (timing dependent)
- clicking rapidly while the game starts "fixes" it

## The fix

`Start-GameFocusGuard.ps1` launches the game (or waits for it) and, for a short guard period,
immediately restores and re-activates the game window whenever it loses the foreground —
an automated version of the rapid clicking.

Requires PowerShell 7 (`pwsh`) on Windows.

## Usage

Launch a game through the script:

```powershell
pwsh -File .\Start-GameFocusGuard.ps1 -Exe "D:\Games\SomeGame\game.exe"
```

Game started by a launcher (GOG Galaxy, Steam, Explorer)? Run the script first, then start the game normally:

```powershell
pwsh -File .\Start-GameFocusGuard.ps1 -Exe "D:\Games\SomeGame\game.exe" -NoStart
```

| Parameter            | Default | Description                                                          |
|----------------------|---------|----------------------------------------------------------------------|
| `-Exe`               | —       | Path to the game executable (required)                               |
| `-Arguments`         | —       | Command-line arguments for the game                                  |
| `-GuardSeconds`      | 45      | How long after launch the focus is defended                          |
| `-ExtraProcessNames` | —       | Additional process names if a launcher starts a different executable |
| `-NoStart`           | off     | Do not launch; wait up to 120 s for the game to be started elsewhere |
| `-Verbose`           | off     | Log every time focus is pulled back                                  |

## Permanent alternative

A DirectDraw wrapper such as [cnc-ddraw](https://github.com/FunkyFr3sh/cnc-ddraw) renders the game
without a real display mode switch, which avoids the problem (and the black-screen resync) entirely.
