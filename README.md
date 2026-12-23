# comfyui-instance-colab-cli

[日本語](README_JP.md)

Run [ComfyUI](https://github.com/comfyanonymous/ComfyUI) on a Google Colab GPU from your Windows browser or [Comfy Desktop](https://github.com/Comfy-Org/desktop) (Remote Connection).
Uses [Colab CLI](https://github.com/googlecolab/google-colab-cli) on WSL2 with SSH port forwarding, so ComfyUI is never exposed to the internet.

## Requirements

- Windows 10/11 with Ubuntu on WSL2
- A Google Colab plan with GPU access (running runtimes consume compute units)

## Setup

In WSL, navigate to this folder and run:

```bash
bash ./setup-wsl.sh
colab usage
```

The first `colab usage` signs you in to your Google account.
Adjust GPU, ports, and other options in `config.env`, or override them in `config.local.env` without editing `config.env`.

## Usage

| Action | Windows | WSL |
|---|---|---|
| Create runtime & open ComfyUI | `start.bat` | `./up.sh` |
| Delete runtime | `stop.bat` | `./down.sh` |
| Update ComfyUI | `update.bat` | `./update.sh` |
| Download a model | `model-download.bat` | `./model-download.sh` |
| Re-authorize or revoke Drive API | `drive-auth.bat` | `./drive-auth.sh` / `./drive-auth.sh revoke` |
| Show status | `status.bat` | `./status.sh` |
| Reconnect a closed tunnel | `start.bat` | `./tunnel.sh` |
| Copy outputs to this PC | | `./pull-outputs.sh` |
| View logs | | `./logs.sh` |
| Open VM shell (root / `comfy` user) | | `./ssh.sh` / `./ssh.sh app` |

Double-click `start.bat` to create the runtime, start ComfyUI, forward the port, and open `http://localhost:8188`.
To auto-retry until a GPU is available, set `RETRY_UNTIL_ASSIGNED=1` in `config.local.env` (interval: `RETRY_INTERVAL_SEC`) or run `start.bat --retry` / `./up.sh --retry`. Set `ON_GPU_MISMATCH=retry` to automatically retry if a different GPU is assigned.

### Comfy Desktop

Once `start.bat` is ready, add a **Remote Connection** in Comfy Desktop pointing to `http://localhost:8188`.
Enable **Auto-download outputs** in connection settings to save generated images and videos directly to your PC.

### Stopping from ComfyUI

Click **Stop** at the top right of ComfyUI to choose an action:

<img src="imgs/toolbar_buttons_en.png" alt="Models and Stop buttons at the top right of ComfyUI" width="138">

- **Disconnect and delete runtime**: Copies outputs to local `outputs/`, saves the environment, and deletes the runtime (stops billing).
- **Disconnect only**: Closes only the SSH tunnel. The runtime keeps running and consuming compute units; reconnect anytime with `start.bat`.
- **Download outputs as ZIP**: Packs outputs on Colab into a single ZIP and downloads it in your browser.

Keep the `start.bat` window open while using ComfyUI—it executes actions triggered from the Stop dialog.

<img src="imgs/stop_dialog_en.png" alt="Stop ComfyUI dialog" width="448">

### Downloading models

Download models from Hugging Face (file page URL) or Civitai (model page URL with a version selected) while the runtime is active:

- **In ComfyUI**: Click **Models** at the top right, choose a folder, paste the URL, and click **Download**. Downloads run on Colab, so closing the dialog does not interrupt them.
- **CLI (`model-download.bat`)**: Select a folder by number, paste the URL, and pick a destination. The window closes on success and stays open on failure.

Destination options:

- **Runtime only**: Downloads to the runtime without recording in the ledger. Removed when the runtime is deleted.
- **Runtime (record in ledger)**: Removed when the runtime is deleted, but stays in ComfyUI's model lists on future runtimes and re-downloads automatically on demand.
- **Runtime and Google Drive**: Downloads to the runtime, records in the ledger, and copies to Drive in the background (usable immediately; copy progress appears at the bottom right).

<img src="imgs/model_download_en.png" alt="Download Model dialog" width="544">

For gated/authenticated models, add your tokens to `config.local.env` before running `start.bat` (each token is sent only to its own site):

```bash
HF_TOKEN=hf_...
CIVITAI_TOKEN=...
```

### Model ledger

Downloaded models (except **Runtime only**) are recorded in a ledger with their path and source URL. Hugging Face URLs are pinned to the exact commit downloaded.

- Stored at `My Drive/ComfyUI-Colab/model-sources.json` (with Drive) or `./model-sources.json` (without Drive), synced automatically with the runtime.
- Recorded models appear in ComfyUI's model lists even if not currently on the runtime or Drive. Use **Remove from ledger** in the Download Model dialog to hide an entry without deleting files.
- Models installed via ComfyUI-Manager or similar tools are not added to the ledger because their source URL is unknown.

### Updating ComfyUI

Startup checks for newer ComfyUI releases and notifies you in the `start.bat` window.

- Run `update.bat` to update to the latest release and restart ComfyUI (or `./update.sh v0.3.60` in WSL for a specific version), then reload the UI.
- Set `AUTO_UPDATE=1` in `config.env` to update automatically on startup (default `0`).
- Custom nodes, settings, and workflows are preserved. Failed updates roll back automatically without overwriting your Drive backup.
- Do not use **Update ComfyUI** inside ComfyUI-Manager—periodic environment saves during an in-app update can save an inconsistent state.

### SageAttention & launch options

- `USE_SAGE_ATTENTION=1` (default) installs and probes SageAttention on startup, launching with `--use-sage-attention` if supported or falling back to standard attention.
- Pass extra flags to `main.py` via `COMFY_EXTRA_ARGS` in `config.env` (e.g. `COMFY_EXTRA_ARGS='--fast fp16_accumulation'`).

### Google Drive models

With `USE_DRIVE=1`, Google Drive is mounted at startup and models under `My Drive/ComfyUI-Colab/models` are exposed to ComfyUI. On first run, open the authorization URL shown in `start.bat`, allow access, and press Enter.

```text
My Drive/
└── ComfyUI-Colab/
    └── models/
        ├── checkpoints/
        ├── diffusion_models/
        ├── text_encoders/
        ├── vae/
        ├── loras/
        └── ...
```

When a node uses a model not yet on the runtime, it is fetched to the runtime first (usually faster than reading large files over FUSE), with progress shown at the bottom right. Configure fetch priority with `MODEL_SOURCE` in `config.env`:

- `MODEL_SOURCE=drive` (default): Drive API parallel download → sequential Drive copy → ledger URL.
- `MODEL_SOURCE=url`: Ledger URL → Drive.

If fetching fails or disk space is low, ComfyUI reads directly from Drive. Models downloaded by ComfyUI-Manager are automatically backed up to Drive once complete.

### Drive API setup (optional)

Enabling the Drive API allows fast parallel downloads from Google Drive (without it, files are copied sequentially):

1. Create a project in the [Google Cloud Console](https://console.cloud.google.com/) (no billing required).
2. Enable the **Google Drive API** under **APIs & Services → Library**.
3. Configure the **OAuth consent screen** as **External** and add your Google account as a test user.
4. Under **Credentials**, create an **OAuth client ID** of type **Desktop app**.
5. Download the JSON and save it here as `drive-oauth-client.json`.

On the next `start.bat`, authorize in the browser that opens.

- Requests read-only Drive access (`drive.readonly`).
- The refresh token stays locally in `.state/drive-token.json`; only a short-lived access token (~1 hour) is sent to the VM and refreshed every 40 minutes.
- In **Testing** mode, authorization expires every 7 days and prompts again. In **Production** mode it does not expire (you can proceed past the "unverified app" warning for your own app).
- Run `drive-auth.bat revoke` to revoke and delete the token.

### Environment backup & restore

ComfyUI, custom nodes, settings, workflows, and installed packages are backed up to `My Drive/ComfyUI-Colab/environment` every `SAVE_INTERVAL_SEC` seconds and before runtime deletion, then restored on new runtimes.
Compatible with the [ComfyUI instance on Colab](https://github.com/NeviumX/ComfyUI-instance-on-colab) notebook when using the same `DRIVE_FOLDER`.

- If saving fails on shutdown, the runtime is not deleted (`stop.bat` prompts whether to delete without saving).
- Startup aborts if the VM's Python version differs from the saved environment; set `RESTORE_ENVIRONMENT=0` to start fresh.
- Models, outputs, `input/`, and `temp/` are excluded from the environment backup.
- Restoring an environment re-runs installed custom nodes. If you suspect a malicious node, start with `RESTORE_ENVIRONMENT=0`.

### User isolation

ComfyUI and custom nodes run on the Colab VM as a non-root user (`comfy`). Custom nodes cannot access tokens (`HF_TOKEN`, etc.) or Drive files outside `DRIVE_FOLDER/models` (mounted read-only). Use `./ssh.sh app` to run `pip` or commands as `comfy`.

If a custom node requires root, set `ISOLATE_COMFY=0` in `config.local.env`, delete the runtime with `stop.bat`, and restart with `start.bat`.

## Notes

- Closing `start.bat` does **not** stop the runtime or billing. Always delete it via **Stop** in ComfyUI or `stop.bat`.
- Deleting the runtime erases all files on Colab; only Drive models/backups and locally copied outputs remain.
- Do not share the same `DRIVE_FOLDER` across two simultaneous runtimes.
- Custom nodes can read/write files inside ComfyUI and access the network—install only trusted ones.
- Colab allows only one SSH session per runtime; use `./ssh.sh` instead of `colab ssh`.
- UI and CLI language defaults to Japanese on Japanese systems and English otherwise. Set `COMFY_COLAB_LANG` (`ja` or `en`) in `config.env` to override.
- To target a non-default WSL distro, set `COMFY_COLAB_WSL_DISTRO` before running `.bat` scripts.
