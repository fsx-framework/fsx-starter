# fsx-starter

<p>
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/Version-0.1.0-CB0219?style=flat-square&labelColor=000000" alt="Version: 0.1.0"></a>
  <a href="https://github.com/fsx-framework/fsx-core"><img src="https://img.shields.io/badge/FSX_Core-1.1.2-CB0219?style=flat-square&labelColor=000000" alt="FSX Core: 1.1.2"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Apache_2.0-555555?style=flat-square&labelColor=000000" alt="License: Apache 2.0"></a>
  <a href="https://discord.gg/6qzN7UUNaG"><img src="https://img.shields.io/badge/Discord-join-5865F2?style=flat-square&labelColor=000000&logo=discord&logoColor=white" alt="Discord: join"></a>
</p>

Sets up a FiveM server with FSX on Pterodactyl or Pelican: the core, all scripts and their settings. Upload one small file, change the start command and press Start.

| Script | |
|---|---|
| [fsx_core](https://github.com/fsx-framework/fsx-core), [fsx_lib](https://github.com/fsx-framework/fsx-lib) | Always there. Everything else needs them |
| [fsx_characters](https://github.com/fsx-framework/fsx-characters) | Choose, create and play characters |
| [fsx_appearance](https://github.com/fsx-framework/fsx-appearance) | Clothing shops, barber, tattoos and outfits, with pictures |
| [fsx_inventory](https://github.com/fsx-framework/fsx-inventory) | Bag, trunk, stashes and drops |
| [fsx_target](https://github.com/fsx-framework/fsx-target) | Third eye |
| [fsx_hud](https://github.com/fsx-framework/fsx-hud) | Health, food, water, money, map and speedometer |
| [fsx_interiors](https://github.com/fsx-framework/fsx-interiors) | Buildings that are empty without it |

You can [leave out](#choose-the-scripts) every one of them except the first two.

## Install

You need a FiveM server on the panel that starts, access to the admin area of the panel, and about 200 MB of space. With txAdmin, finish its setup first.

1. **Upload:** stop the server. Download `fsx-starter-0.1.0.zip` from the [releases](https://github.com/fsx-framework/fsx-starter/releases), upload it under **Files** and unarchive it. The new folder is called `fsx-starter`.
2. **Start command:** in the admin area, open the server's **Startup** page and put this in front of the start command, with a space behind it. Leave the rest as it is:

   ```sh
   exec bash fsx-starter/start.sh
   ```
3. **Start** the server.

The first start downloads everything, which takes about a minute. The console names each step, and `"event":"link","state":"active"` once the server is connected to the core. Join and create a character.

## Choose the scripts

The first start writes `fsx-scripts.txt`. Write `no` behind a script that you do not want, and restart the server in the panel:

```
hud = no
```

It is not started any more, and its files and settings stay. With `yes` it is back. To choose before the first start, copy `fsx-starter/fsx-scripts.txt` next to the folder `fsx-starter` and change it there.

Without `characters` you need a character script of your own. Until then, players type `/char_new 1 <name>` and `/char_play 1` in the chat.

## Settings

| File | What you change there |
|---|---|
| `settings.cfg` | How the scripts look and behave: colours, keys, positions, prices. Every setting is in it, switched off. Remove the `# ` in front of a line and change the value |
| `fsx-world/fsx.toml` | The world: jobs, pay, items, what a new character gets, staff |
| `server.cfg` | The server itself, and your own scripts, below the line `exec fsx.cfg` |
| `config.lua` of a script | What is not in `settings.cfg` |

`fsx.cfg` is written at every start, so do not change it. With txAdmin, `server.cfg`, `settings.cfg` and `resources` are in `txData/<name>/`.

Restart the server after a change. For `settings.cfg`, `exec settings.cfg` in the console is enough.

### Your first police chief

Type this in the console of the panel while nobody plays:

```
fsx characters list
fsx groups grant --character <character ID> --group police --grade 2 --reason "first chief" --operator <your name>
```

More commands are in the [guide of the core](https://github.com/fsx-framework/fsx-core/blob/main/docs/containers.md#commands).

### Your own FSX scripts

Put them into a folder of their own, such as `resources/[scripts]`, and start them in `server.cfg` below `exec fsx.cfg`. A script that asks for access is approved in the console of the panel, followed by a restart:

```
fsx resources sync --resources resources --apply
```

It approves every script in the folder. Leave `--apply` out to see the list first.

## Update

1. Stop the server.
2. Delete the folder `fsx-starter`, upload the new version and unarchive it.
3. Start the server.

New versions of the core and the scripts are downloaded, and your world gets a backup before it is updated. Files that you changed in a script stay as you left them. If the new version changed the same file, yours is put into `fsx-installed/changed`, and the console names it.

## Remove

Take `exec bash fsx-starter/start.sh` out of the start command and the line `exec fsx.cfg` out of `server.cfg`. Then delete `fsx`, `fsx-starter`, `fsx-installed`, and `[fsx]` and `[fsx-modules]` in `resources`. Your players are in `fsx-world`.

## Troubleshooting

| The console says | What to do |
|---|---|
| `could not be downloaded` | The server cannot reach github.com. Download the file that it names on your computer and upload it into `fsx-starter/downloads` |
| `FSX was put into this server by hand before` | Do what the lines below it say. Your world stays |
| `finish the setup in txAdmin` | Open txAdmin, finish its setup, then restart the server in the panel |
| `the line "exec fsx.cfg" is switched off` | Remove the `#` in front of that line in `server.cfg` |
| `the core cannot start, see the lines above` | A mistake in `fsx-world/fsx.toml`. The line above names it |
| `is left out this time` | A script could not be downloaded. The rest runs. Restart the server later |

Still stuck? Ask on [Discord](https://discord.gg/6qzN7UUNaG).

## Other places

`start.sh` needs `bash`, `curl`, `unzip` and glibc 2.34 or newer, as in Debian 12 and Ubuntu 22.04. `FSX_WORLD` names another folder for the world, and `FSX_SERVER_DATA` the folder with `server.cfg` when it is not found.

## License

Apache 2.0, see [LICENSE](LICENSE).
