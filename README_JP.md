# comfyui-instance-colab-cli

[English](README.md)

Google Colab の GPU 上で [ComfyUI](https://github.com/comfyanonymous/ComfyUI) を動かし、Windows のブラウザや [Comfy Desktop](https://github.com/Comfy-Org/desktop)（Remote Connection）から利用するためのスクリプトです。
WSL2 上の [Colab CLI](https://github.com/googlecolab/google-colab-cli) と SSH ポート転送を使うため、ComfyUI をインターネットに公開せずに安全に利用できます。

## 必要な環境

- Windows 10/11 + WSL2（Ubuntu）
- GPU を利用できる Google Colab プラン（ランタイム稼働中はコンピューティングユニットを消費します）

## セットアップ

WSL でこのフォルダーに移動し、以下を実行します。初回の `colab usage` で Google アカウントの認証を行います。

```bash
bash ./setup-wsl.sh
colab usage
```

GPU やポートなどの設定は `config.env` で変更できます。個人設定やトークンは `config.local.env` に書くと、`config.env` を書き換えずに上書きできます。

## 使い方

| 操作 | Windows | WSL |
|---|---|---|
| ランタイム作成・ComfyUI 起動 | `start.bat` | `./up.sh` |
| ランタイム削除 | `stop.bat` | `./down.sh` |
| ComfyUI の更新 | `update.bat` | `./update.sh` |
| モデルのダウンロード | `model-download.bat` | `./model-download.sh` |
| Drive API の再認可・取り消し | `drive-auth.bat` | `./drive-auth.sh` / `./drive-auth.sh revoke` |
| ステータス確認 | `status.bat` | `./status.sh` |
| トンネル再接続 | `start.bat` | `./tunnel.sh` |
| 出力ファイルをローカルへコピー | | `./pull-outputs.sh` |
| ログ表示 | | `./logs.sh` |
| VM へ SSH 接続（root / `comfy` ユーザー） | | `./ssh.sh` / `./ssh.sh app` |

`start.bat` をダブルクリックすると、ランタイム作成・ComfyUI 起動・ポート転送を行い、ブラウザで `http://localhost:8188` を開きます。
GPU の空きが出るまで自動でリトライしたい場合は、`config.local.env` に `RETRY_UNTIL_ASSIGNED=1`（間隔は `RETRY_INTERVAL_SEC`）を設定するか、`start.bat --retry` / `./up.sh --retry` で起動します。`ON_GPU_MISMATCH=retry` を設定すると、期待と異なる GPU が割り当てられた場合も自動で取り直します。

### Comfy Desktop から使う

`start.bat` の準備が完了したら、Comfy Desktop で **Remote Connection** を新規作成し、URL に `http://localhost:8188` を指定します。
接続設定で **Auto-download outputs** をオンにすると、生成した画像や動画が自動で PC に保存されます。

### ComfyUI 画面からの終了操作

画面右上の **停止** ボタンから操作できます。

<img src="imgs/toolbar_buttons.png" alt="画面右上の「モデル」と「停止」ボタン" width="126">

- **接続を解除してランタイムを削除**: 出力をローカルの `outputs` にコピーし、環境を保存したうえでランタイムを削除します（課金停止）。
- **接続だけを解除**: SSH トンネルのみ閉じます。ランタイムは稼働し続け課金も継続します。`start.bat` で再接続できます。
- **出力を ZIP でダウンロード**: Colab 上の出力を 1 つの ZIP にまとめてブラウザからダウンロードします。

ボタン操作は `start.bat` のウィンドウが処理するため、利用中はウィンドウを開いたままにしてください。

<img src="imgs/stop_dialog.png" alt="ComfyUI を停止ダイアログ" width="448">

### モデルのダウンロード

ランタイム稼働中に、Hugging Face（ファイルページの URL）または Civitai（バージョン選択済みのモデルページ URL）からモデルをダウンロードできます。

- **ComfyUI 画面**: 右上の **モデル** ボタンから保存先フォルダーと URL を指定して **ダウンロード** を押します。ダウンロードは Colab 側で進むため、ダイアログを閉じても継続します。
- **CLI（`model-download.bat`）**: 番号でフォルダーを選び、URL と保存先を指定します。成功時はウィンドウが自動で閉じ、失敗時はエラー確認のため開いたままになります。

保存先は 3 つから選べます。

- **ランタイムのみ**: ランタイムに保存するだけで台帳には記録しません。ランタイム削除時に一覧からも消えます。
- **ランタイム（台帳に記録）**: ランタイム削除でファイルは消えますが、台帳に残るため次回以降もモデル一覧に表示され、使用時に自動で再ダウンロードされます。
- **ランタイムと Google ドライブ**: ランタイムにダウンロードして台帳に記録し、続けてバックグラウンドでドライブにコピーします（ダウンロード完了時点ですぐ使用可能、コピー進捗は画面右下に表示）。

<img src="imgs/model_download.png" alt="モデルをダウンロードダイアログ" width="544">

認証が必要なモデルは、`config.local.env` にトークンを設定してから `start.bat` で起動します（各トークンは対応サイトのみに送信されます）。

```bash
HF_TOKEN=hf_...
CIVITAI_TOKEN=...
```

### モデル台帳

**ランタイムのみ** 以外でダウンロードしたモデルは、保存先と元 URL が台帳に記録されます（Hugging Face はダウンロード時のコミットに固定）。

- ドライブ使用時は `マイドライブ/ComfyUI-Colab/model-sources.json`、未使用時は本フォルダーの `model-sources.json` に保存され、ランタイムと自動同期されます。
- 台帳にあるモデルはランタイムやドライブに無くても ComfyUI の一覧に表示されます。不要な項目はダウンロードダイアログの **台帳から外す** で非表示にできます（ファイル自体は削除されません）。
- ComfyUI-Manager などで取得したモデルは取得元が不明なため台帳には入りません。

### ComfyUI の更新

起動時に新しいリリースの有無を確認し、あれば `start.bat` のウィンドウに通知します。

- `update.bat` で最新リリースへ更新して再起動します（バージョン指定は WSL で `./update.sh v0.3.60`）。完了後は画面を再読み込みしてください。
- `config.env` で `AUTO_UPDATE=1` にすると起動時に自動更新します（既定は `0`）。
- カスタムノード・設定・ワークフローは維持され、更新失敗時は自動で元のバージョンに戻ります。
- ComfyUI-Manager の **Update ComfyUI** は使わないでください（更新中の定期保存で環境が不整合になる恐れがあります）。

### SageAttention と起動オプション

- `USE_SAGE_ATTENTION=1`（既定）により、起動時に SageAttention をインストール・検証し、動作すれば `--use-sage-attention` 付きで起動します（不可なら標準の Attention にフォールバック）。
- 追加の起動引数は `config.env` の `COMFY_EXTRA_ARGS` にスペース区切りで指定できます（例: `COMFY_EXTRA_ARGS='--fast fp16_accumulation'`）。

### Google ドライブのモデル

`USE_DRIVE=1` のとき、起動時に Google ドライブをマウントし、`マイドライブ/ComfyUI-Colab/models` のモデルを ComfyUI から利用できるようにします。初回は `start.bat` に表示される URL をブラウザで開いて許可し、Enter を押してください。

```text
マイドライブ/
└── ComfyUI-Colab/
    └── models/
        ├── checkpoints/
        ├── diffusion_models/
        ├── text_encoders/
        ├── vae/
        ├── loras/
        └── ...
```

ランタイムに無いモデルがノードで使われると、FUSE 経由の直接読み込みより高速なため、まずランタイムへ取得してから読み込みます（進捗は画面右下に表示）。取得順は `config.env` の `MODEL_SOURCE` で指定できます。

- `MODEL_SOURCE=drive`（既定）: Drive API 並列ダウンロード → ドライブからコピー → 台帳の元 URL
- `MODEL_SOURCE=url`: 台帳の元 URL → Google ドライブ

<img src="imgs/dl_progress.png" alt="画面右下のモデル取得進捗" width="400">

取得に失敗した場合やディスク空き容量が足りない場合はドライブから直接読み込みます。ComfyUI-Manager などが保存したモデルも、書き込み完了後に自動でドライブへコピーされます。

### Drive API の設定（任意）

Drive API を設定すると、Google ドライブのモデルを並列で高速にダウンロードできます（未設定でも順次コピーで動作します）。

1. [Google Cloud コンソール](https://console.cloud.google.com/) でプロジェクトを作成します（請求先アカウント不要）。
2. **API とサービス → ライブラリ** から **Google Drive API** を有効にします。
3. **OAuth 同意画面** で対象を **外部** にし、自分の Google アカウントをテストユーザーに追加します。
4. **認証情報** から種類を **デスクトップ アプリ** として **OAuth クライアント ID** を作成します。
5. JSON をダウンロードし、このフォルダーに `drive-oauth-client.json` として保存します。

次回の `start.bat` 起動時にブラウザで認可すると有効になります。

- 権限は Google ドライブの読み取り専用（`drive.readonly`）のみです。
- リフレッシュトークンはローカルの `.state/drive-token.json` にのみ保存され、VM には約 1 時間で失効するアクセストークンのみを 40 分ごとに送信します。
- OAuth 同意画面が「テスト」の場合は 7 日ごとに再認可が必要です。「本番環境」にすると期限切れしなくなります（自作アプリのため「確認されていないアプリ」の警告はそのまま進んで問題ありません）。
- 認可を取り消すには `drive-auth.bat revoke` を実行します。

### 環境の保存と復元

ComfyUI 本体・カスタムノード・設定・ワークフロー・インストール済みパッケージを、`マイドライブ/ComfyUI-Colab/environment` に `SAVE_INTERVAL_SEC` 秒ごと、およびランタイム削除前に保存し、次回起動時に復元します。
同じ `DRIVE_FOLDER` を指定すれば、[ComfyUI instance on Colab](https://github.com/NeviumX/ComfyUI-instance-on-colab) ノートブックとモデル・環境を共有できます。

- 削除前の保存に失敗した場合、ランタイムは削除されません（`stop.bat` では保存せず削除するか確認します）。
- 保存時と VM の Python バージョンが異なる場合は起動を中止します。新しく作り直す場合は `RESTORE_ENVIRONMENT=0` を設定してください。
- モデル、出力、`input/`、`temp/` は環境バックアップの対象外です。
- 復元時は保存済みのカスタムノードが再実行されます。不審なノードが混入した場合は `RESTORE_ENVIRONMENT=0` で起動してください。

### ComfyUI の実行ユーザー（分離）

ComfyUI とカスタムノードは Colab VM 上で非 root ユーザー（`comfy`）として動作します。カスタムノードからは `HF_TOKEN` などのトークンや `DRIVE_FOLDER/models`（読み取り専用）以外のドライブファイルにアクセスできません。`pip` などを実行したい場合は `./ssh.sh app` で `comfy` ユーザーとして接続してください。

root 権限が必要なカスタムノードを使う場合は、`config.local.env` に `ISOLATE_COMFY=0` を追記し、`stop.bat` でランタイムを削除してから `start.bat` で再起動してください。

## 注意事項

- `start.bat` のウィンドウを閉じてもランタイムは停止せず課金が続きます。終了時は必ず ComfyUI の **停止** ボタンか `stop.bat` で削除してください。
- ランタイム削除で Colab 上のファイルはすべて消去されます（残るのはドライブのモデル・バックアップとローカルにコピーした出力のみ）。
- 同じ `DRIVE_FOLDER` を 2 つのランタイムから同時に使用しないでください。
- カスタムノードは ComfyUI 内のファイル操作や外部通信が可能なため、信頼できるもののみ導入してください。
- Colab ランタイムへの SSH 接続は同時 1 本までです。手動接続には `colab ssh` ではなく `./ssh.sh` を使ってください。
- 表示言語は日本語環境なら日本語、それ以外は英語になります。`config.env` の `COMFY_COLAB_LANG`（`ja` / `en`）で固定できます。
- 既定以外の WSL ディストリビューションを使う場合は、環境変数 `COMFY_COLAB_WSL_DISTRO` を設定してから `.bat` を実行してください。
