# VIctory Easy Setup

A one-file, double-click setup tool for [VIctory-Belobug-AMD](https://github.com/Belobug/VIctory-Belobug-AMD).
It is made for people who are not comfortable with command lines. It asks simple questions and does the rest.

> **No game files are included or downloaded.** You need your **own** copy of the game.
> This tool is not affiliated with or endorsed by the game's developer or publisher.

## Download

**[⬇ Download VIctory-Setup.bat](https://github.com/0xiiii/victory-setup-tool/releases/latest/download/VIctory-Setup.bat)**

## How to use

1. Double-click **`VIctory-Setup.bat`**.
   If Windows says *"Windows protected your PC"*, click **More info**, then **Run anyway**.
2. Type **1** and press **Enter**.
3. Follow the questions on screen. Press **Enter** to say yes.
   If Windows asks *"Do you want to allow this app to make changes?"*, click **Yes**.
4. When asked, pick the folder that holds **your copy of the game**.
5. When it says **All done!**, double-click **Play VIctory** on your desktop.

The first setup takes about an hour, most of it waiting while VIctory is built.

## What it does

1. **Checks your PC**: 64-bit Windows, a processor with AVX2, memory and graphics card.
2. **Installs the tools VIctory needs** with Microsoft's `winget`: Git, Rust and the Visual Studio C++ Build Tools. It asks first.
3. **Downloads VIctory** to `C:\VIctory` (you can choose another folder).
4. **Asks for your game folder**, finds the game's program, and writes `victory.toml`.
5. **Builds VIctory** and **prepares the game's shaders** ahead of time.
6. **Adds desktop shortcuts**: *Play VIctory* and *VIctory Setup and Help*.

After you play, it prepares the graphics cache (`victory warm --used`) so later starts stutter less.

## The Setup and Help menu

| Key | What it does |
|---|---|
| 1 | Play |
| 2 | Play in **Safe mode** (try this first if the game is broken) |
| 3 | Play with **ray tracing** (prettier, slower) |
| 4 | **Update** VIctory |
| 5 | Switch between keyboard & mouse and controller |
| 6 | Change the game folder |
| 7 | **Get help**: copies your PC info and the end of the last game log, ready to paste on Discord |
| 8 | **Repair**: run the full setup again |

Logs are kept in `%LOCALAPPDATA%\victory-setup\logs`.

## Requirements

- Windows 10 or 11, 64-bit
- A processor with AVX2
- A DirectX 12 graphics card with Shader Model 6.6 and mesh shaders; 12 GB of video memory or more recommended
- 64 GB of RAM recommended (32 GB may work)
- About 20 GB of free disk space
- Your own copy of the game

## For people sharing this tool

The settings are at the top of `VIctory-Setup.bat`:

```powershell
$RepoUrl        = 'https://github.com/Belobug/VIctory-Belobug-AMD.git'
$HelpChannel    = '#gtavi-general'
$DefaultInstall = 'C:\VIctory'
```

## Credits

VIctory is by [Marvisak](https://github.com/Marvisak/VIctory), [Belobug](https://github.com/Belobug/VIctory-Belobug-AMD)
and many other contributors (GPL-3.0-or-later). This repository only holds the setup tool.
