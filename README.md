# OneDrive Folders for Omarchy

An [Omarchy](https://omarchy.org/) shell plugin that lets you choose which root folders of your OneDrive sync to this computer.

![An Omarchy desktop with the OneDrive Folders panel open under its cloud icon in the bar](preview-fullscreen.jpg)

Click the cloud icon in the bar to open a panel listing every root folder in your OneDrive account. Folders that sync locally are checked. Check a folder to start syncing it, uncheck one to stop syncing it and delete its local copy.

It is a front end for the [abraunegg `onedrive` client](https://github.com/abraunegg/onedrive) and its `sync_list` file. It does not sync anything itself.

## Requirements

- Omarchy with the Omarchy shell
- The `onedrive` client (abraunegg), signed in, with its config in `~/.config/onedrive/`
- A `sync_list` with at least one entry (selective sync already in use)
- `curl`, `jq`, and systemd user services

Tested with `onedrive` v2.5.12 on a personal Microsoft account.

## Install

```bash
omarchy plugin add https://github.com/TechPreacher/omarchy-onedrive-folders.git --enable
```

Update later with `omarchy plugin update techpreacher.onedrive-folders`.

Remove it with `omarchy plugin remove techpreacher.onedrive-folders`. Your `sync_list` and synced files stay as they are.

## Use

![The OneDrive Folders panel listing root folders with checkboxes](preview.png)

1. Click the cloud icon. The folder list loads each time the panel opens.
2. Click folders to check or uncheck them. Changed rows are tagged "will sync" or "local files will be deleted".
3. Press **Apply changes**. If a folder is being unchecked, press the button a second time to confirm the delete.

While OneDrive is syncing, the list is locked and the panel checks every five seconds until the sync is done. Nothing runs while the panel is closed.

Keyboard: arrow keys move, Enter toggles or applies, `r` refreshes, Esc closes.

## What Apply does

Apply runs as a detached systemd user unit named `onedrive-folders-apply`, so it survives a shell reload. In order:

1. Stops `onedrive.service` if it is running.
2. Syncs each folder that is being removed one last time, so pending local changes are uploaded first.
3. Rewrites `~/.config/onedrive/sync_list`. The previous version is kept as `sync_list.prev`. Comments, exclusions, and entries for other folders are left untouched.
4. Runs `onedrive --sync --resync --resync-auth`, which the client requires after a `sync_list` change.
5. Deletes the local copy of each unchecked folder from your sync directory.
6. Starts `onedrive.service` again if it was running before.

If a step fails, later steps are skipped and the panel shows an error. Read the log with:

```bash
journalctl --user -u onedrive-folders-apply
```

## Safety

Omarchy plugins run unsandboxed inside the shell. Read the code before you enable it. In particular, this plugin:

- **Deletes local files.** Unchecking a folder removes its local copy with `rm -rf` after the resync. The files stay in OneDrive. Changes that could not be uploaded in step 2 abort the apply before anything is deleted.
- **Reads the `onedrive` client's refresh token** from `~/.config/onedrive/refresh_token` to list your folders through Microsoft Graph. The token is sent only to `login.microsoftonline.com`, and the resulting access token only to `graph.microsoft.com`. Neither is stored or logged.
- **Refuses to empty `sync_list`.** An empty `sync_list` turns selective sync off and the client would download your whole account.

## Limits

- Root folders only. Sub-folder entries already in `sync_list` count as their root folder being synced, and unchecking that root removes all of them.
- Up to 999 root items are listed.
- Personal Vault is listed but the client cannot sync it.
- Default client config directory only (`~/.config/onedrive`); no multi-account support.
- English only. Add a language by dropping `i18n/<code>.json` next to `en.json`.

## Development

```bash
./test.sh                     # sync_list rewrite and folder name validation
omarchy plugin validate .     # manifest check
./onedrive-folders list       # JSON the panel reads
```

## License

MIT
