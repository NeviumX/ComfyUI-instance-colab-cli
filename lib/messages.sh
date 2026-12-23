#!/usr/bin/env bash
# スクリプトが表示する文章を日本語と英語でまとめたファイル。
# `msg キー 引数...` で、選ばれた言語の文章を返す。文章は printf の書式で、%s に引数が入る。改行は付かない。
# 文章に % を書くときは %% にする。
#
# 言語は次の順で決める。
#   1. COMFY_COLAB_LANG が ja か en ならそれに従う
#   2. LC_ALL / LC_MESSAGES / LANG が ja で始まれば日本語、ほかの言語が指定されていれば英語
#   3. C や POSIX のように言語の指定がなく、WSL 上で動いているときは Windows の表示言語に合わせる
#   4. どれにも当てはまらなければ英語
# MSG_LANG がすでに決まっているときは判定しない。Colab VM 側にはこの値を渡している。

_detect_msg_lang() {
    local v ui
    case "${COMFY_COLAB_LANG:-}" in
        ja|en) echo "$COMFY_COLAB_LANG"; return ;;
    esac
    for v in "${LC_ALL:-}" "${LC_MESSAGES:-}" "${LANG:-}"; do
        [[ -n "$v" ]] || continue
        case "$v" in
            ja*) echo ja; return ;;
            C|C.*|POSIX|POSIX.*) break ;;
            *) echo en; return ;;
        esac
    done
    if [[ -n "${WSL_DISTRO_NAME:-}" ]] && command -v powershell.exe >/dev/null 2>&1; then
        ui="$(cd /mnt/c 2>/dev/null || true; powershell.exe -NoProfile -NonInteractive -Command \
            '[Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName' 2>/dev/null | tr -d '\r\n ')"
        if [[ "$ui" == ja ]]; then echo ja; return; fi
    fi
    echo en
}
MSG_LANG="${MSG_LANG:-$(_detect_msg_lang)}"

declare -A _MSG_JA=() _MSG_EN=()
# 文章を登録する: _m キー 日本語 英語
_m() { _MSG_JA[$1]="$2"; _MSG_EN[$1]="$3"; }

msg() {
    local key="$1" fmt
    shift
    if [[ "$MSG_LANG" == ja ]]; then fmt="${_MSG_JA[$key]-}"; else fmt="${_MSG_EN[$key]-}"; fi
    [[ -n "$fmt" ]] || fmt="[$key]"
    # shellcheck disable=SC2059
    printf "$fmt" "$@"
}

# ===== 共通 =====
_m cmd_missing \
    "%s が見つかりません。先に ./setup-wsl.sh を実行してください。" \
    "%s not found. Run ./setup-wsl.sh first."
_m bad_choice \
    "設定 %s の値 '%s' は無効です（有効な値: %s）。" \
    "Invalid value '%s' for %s (valid choices: %s)."
_m bad_positive_int \
    "設定 %s の値 '%s' は 1 以上の整数にしてください。" \
    "Setting %s ('%s') must be an integer >= 1."
_m no_runtime_skip_ssh \
    "ランタイム %s が存在しないため、SSH 接続をスキップします。" \
    "Runtime %s does not exist; skipping SSH."
_m runtime_missing_start \
    "ランタイム %s が見つかりません。start.bat または ./up.sh で起動してください。" \
    "Runtime %s was not found. Start it with start.bat or ./up.sh."
_m ssh_no_response \
    "SSH の応答がありません。" \
    "No response over SSH."
_m ssh_busy_429 \
    "別の colab ssh がこのランタイムに接続中です。手動で開いた colab ssh を閉じてください（%s/6 回目）。" \
    "Another colab ssh session is connected to this runtime. Please close it (attempt %s/6)."
_m ssh_waiting \
    "SSH 接続を待機しています…（%s/6 回目）" \
    "Waiting for SSH connection… (attempt %s/6)"
_m ssh_failed \
    "SSH で接続できませんでした。ssh_config を確認し、./ssh.sh -v true で詳細を確認してください。" \
    "Failed to connect over SSH. Check ssh_config and run ./ssh.sh -v true for details."
_m ssh_failed_429 \
    "SSH で接続できませんでした。別の colab ssh が接続中の場合は閉じてください（HTTP 429 は同時接続制限によるエラーです）。" \
    "Failed to connect over SSH. If another colab ssh session is open, close it (HTTP 429 indicates a concurrent connection conflict)."
_m node_upload_failed \
    "カスタムノードを Colab VM へ送信できませんでした。" \
    "Failed to upload the custom node to the Colab VM."

# ===== Google ドライブ =====
_m drive_already \
    "Google ドライブはマウント済みです。" \
    "Google Drive is already mounted."
_m drive_mounting \
    "Google ドライブをマウントします。開いたブラウザでアクセスを許可し、このウィンドウで Enter を押してください（2 分以内に完了してください）。" \
    "Mounting Google Drive. Allow access in the browser window that opens, then press Enter here (complete within 2 minutes)."
_m drive_ready \
    "Google ドライブの %s にあるモデルを使用します。" \
    "Using models from %s on Google Drive."
_m drive_failed \
    "Google ドライブをマウントできませんでした。モデルは Colab VM 内のみに保存され、ランタイム削除時に消去されます。" \
    "Failed to mount Google Drive. Models will only be stored on the Colab VM and erased when the runtime is deleted."
_m drive_flushing \
    "Google ドライブへの書き込みを反映し、アンマウントしています…" \
    "Flushing writes to Google Drive and unmounting…"
_m drive_flushed \
    "Google ドライブをアンマウントしました。" \
    "Google Drive unmounted."
_m drive_flush_failed \
    "Google ドライブのアンマウントを確認できませんでした。直前に保存したモデルが反映されているか、Google ドライブ上で確認してください。" \
    "Could not verify that Google Drive was unmounted. Please check Google Drive to confirm any recently saved models."

# ===== 環境の保存 =====
_m env_saving \
    "環境を Google ドライブに保存しています…" \
    "Saving environment to Google Drive…"
_m env_save_failed \
    "環境を Google ドライブに保存できませんでした。" \
    "Failed to save environment to Google Drive."
_m env_delete_anyway \
    "保存せずにランタイムを削除しますか？前回の保存以降の変更は失われます。 [y/N] " \
    "Delete the runtime without saving? Changes since the last save will be lost. [y/N] "
_m not_deleted \
    "ランタイムは削除していません。課金は継続しています。原因を解消してから再度削除してください。" \
    "The runtime was not deleted and continues to consume compute units. Fix the issue and try deleting it again."

# ===== update.sh =====
_m updating \
    "ComfyUI を %s に更新します。更新中は ComfyUI が停止します。" \
    "Updating ComfyUI to %s. ComfyUI will stop during the update."
_m restarting \
    "ComfyUI を再起動しています…" \
    "Restarting ComfyUI…"
_m update_finished \
    "更新が完了しました。ブラウザまたは Comfy Desktop の画面を再読み込みしてください。" \
    "Update complete. Please reload ComfyUI in your browser or Comfy Desktop."
_m update_failed \
    "更新に失敗しました。上記のメッセージを確認してください。ComfyUI は元のバージョンで稼働しています。" \
    "Update failed. Check the messages above. ComfyUI is still running on the previous version."
_m u_not_ready \
    "このランタイムでは、まだ ComfyUI のセットアップが完了していません。先に start.bat で起動してください。" \
    "ComfyUI has not been set up on this runtime yet. Start it with start.bat first."
_m u_stopping \
    "ComfyUI と定期保存を停止しています…" \
    "Stopping ComfyUI and periodic environment saves…"

# ===== model-download.sh =====
_m md_list_failed \
    "モデルフォルダーの一覧を取得できませんでした。" \
    "Failed to fetch the list of model folders."
_m md_folders \
    "保存先フォルダー:" \
    "Destination folders:"
_m md_pick_folder \
    "番号を入力してください（Enter のみで %s）: " \
    "Enter a number (press Enter for %s): "
_m md_bad_number \
    "一覧にある番号を入力してください。" \
    "Please enter a valid number from the list."
_m md_url \
    "Hugging Face のファイルページ、または Civitai のモデルページの URL: " \
    "URL of a Hugging Face file page or a Civitai model page: "
_m md_filename \
    "ファイル名（空欄の場合は元のファイル名を使用）: " \
    "File name (leave blank to use the original name): "
_m md_where \
    "保存する場所:\n  1) ランタイムのみ\n  2) ランタイム（台帳に記録）\n  3) ランタイムと Google ドライブ" \
    "Save to:\n  1) Runtime only\n  2) Runtime (record in ledger)\n  3) Runtime and Google Drive"
_m md_where_prompt \
    "番号を入力してください（Enter のみで %s）: " \
    "Enter a number (press Enter for %s): "
_m md_no_drive \
    "Google ドライブがマウントされていないため、3 は選択できません。" \
    "Google Drive is not mounted, so option 3 is unavailable."
_m md_starting \
    "%s にダウンロードを開始します。" \
    "Downloading to %s…"
_m md_failed \
    "ダウンロードに失敗しました。上記のエラー内容を確認してください。" \
    "Download failed. Check the error message above."
_m md_done \
    "完了しました。" \
    "Done."
_m token_invalid \
    "%s に使用できない文字が含まれているため、送信をスキップしました。" \
    "%s contains invalid characters and will not be sent."
_m drive_api_no_client \
    "Drive API の OAuth クライアント設定ファイル %s が見つからないため、Google ドライブのモデルは Drive API を使わずにコピーします。" \
    "Drive API OAuth client file %s not found; models on Google Drive will be copied without the Drive API."
_m drive_api_authorize \
    "Drive API を認可します（Google ドライブの読み取り権限のみを許可します）。" \
    "Authorizing Drive API (read-only access to Google Drive)."
_m drive_api_auth_failed \
    "Drive API を認可できませんでした。Google ドライブのモデルは Drive API を使わずにコピーします。再度認可するには drive-auth.bat を実行してください。" \
    "Failed to authorize the Drive API. Models on Google Drive will be copied without it. Run drive-auth.bat to authorize again."
_m drive_api_reauthorize \
    "Drive API のトークンが無効になったため、再認可を行います。" \
    "The Drive API token has expired or been revoked; re-authorizing…"
_m drive_api_token_failed \
    "Drive API のトークンを更新できませんでした。Google ドライブのモデルは Drive API を使わずにコピーします。" \
    "Failed to refresh the Drive API token. Models on Google Drive will be copied without it."
_m drive_api_send_failed \
    "Drive API のトークンを VM に送信できませんでした。" \
    "Failed to send the Drive API token to the VM."
_m drive_api_sent \
    "Drive API のトークンを VM に送信しました。" \
    "Sent the Drive API token to the VM."
_m drive_api_not_running \
    "ランタイムが起動していないか、Google ドライブがマウントされていないため、トークンは次回の起動時に送信します。" \
    "No active runtime or mounted Google Drive found; the token will be sent on the next start."
_m ledger_upload_failed \
    "モデルの台帳を VM に送信できませんでした。" \
    "Failed to upload the model ledger to the VM."
_m ledger_pull_failed \
    "モデルの台帳をローカルに保存できませんでした。" \
    "Failed to pull the model ledger locally."
_m token_upload_failed \
    "モデルダウンロード用のトークンを VM に送信できませんでした。" \
    "Failed to send model download tokens to the VM."

# ===== 起動待ちと復旧 =====
_m why_port_in_use \
    "ポート %s が使用中のため ComfyUI を起動できませんでした" \
    "ComfyUI could not start because port %s is already in use"
_m why_exited \
    "ComfyUI が起動途中で終了しました" \
    "ComfyUI exited during startup"
_m why_not_running \
    "Colab 上で ComfyUI が稼働していません" \
    "ComfyUI is not running on Colab"
_m retry_setup \
    "%s。Colab 側で再起動します（%s/%s 回目）。" \
    "%s. Restarting on Colab (attempt %s/%s)…"
_m retry_exhausted \
    "%s。%s 回再試行しましたが起動できませんでした。./logs.sh でログを確認してください。" \
    "%s. Failed to start after %s retries. Check the logs with ./logs.sh."
_m start_timeout \
    "%s 分経過しても起動しませんでした。./logs.sh でログを確認してください。" \
    "ComfyUI did not start within %s minutes. Check the logs with ./logs.sh."
_m comfy_unresponsive_redo \
    "Colab 上の ComfyUI が応答しません。再起動します…" \
    "ComfyUI on Colab is not responding. Restarting…"

# ===== 出力の回収 =====
_m pull_none \
    "コピーする出力ファイルはありません。" \
    "No output files to copy."
_m pull_start \
    "ComfyUI の出力を %s にコピーしています…" \
    "Copying ComfyUI outputs to %s…"
_m pull_done \
    "%s 件のファイルを %s にコピーしました（ローカルに同名ファイルがある場合は上書きせず残しています）。" \
    "Copied %s files to %s (existing local files were preserved)."
_m pull_failed \
    "出力ファイルのコピーに失敗しました。" \
    "Failed to copy output files."

# ===== トンネルと監視 =====
_m tunnel_already \
    "トンネルは別のウィンドウですでに確立されています。" \
    "The tunnel is already active in another window."
_m local_port_busy \
    "ローカルのポート %s は別のプログラムが使用しています。config.env の LOCAL_PORT を変更してください。" \
    "Local port %s is already in use by another program. Change LOCAL_PORT in config.env."
_m tunnel_closed \
    "トンネルを閉じました。ランタイムを削除していない場合は課金が継続するため、stop.bat または ./down.sh で削除してください。" \
    "Tunnel closed. If you have not deleted the runtime, it will continue consuming compute units. Delete it with stop.bat or ./down.sh."
_m tunnel_failed \
    "トンネルを確立できませんでした。" \
    "Failed to open the tunnel."
_m tunnel_unreachable \
    "トンネル経由で ComfyUI に接続できませんでした。" \
    "Could not reach ComfyUI through the tunnel."
_m ready \
    "準備が完了しました。" \
    "Ready."
_m tunnel_hold \
    "このウィンドウを開いている間、トンネル接続が維持されます。切断するには Ctrl+C を押してください。ランタイムの削除は ComfyUI 画面右上の「停止」ボタンから行えます。" \
    "The tunnel stays active while this window is open. Press Ctrl+C to disconnect. Use the Stop button at the top right of ComfyUI to delete the runtime."
_m runtime_stopped \
    "ランタイム %s は停止しました。" \
    "Runtime %s has stopped."
_m tunnel_stuck \
    "Colab 側の ComfyUI は稼働していますが、トンネルが応答しません。再接続します…" \
    "ComfyUI is running on Colab, but the tunnel is unresponsive. Reconnecting…"
_m relink_retry_later \
    "トンネルを再接続できませんでした。次回の確認時に再試行します。" \
    "Failed to reopen the tunnel. Will retry on the next check."
_m comfy_down_recovering \
    "Colab 側の ComfyUI が応答しません。復旧を試みています…" \
    "ComfyUI on Colab is not responding. Attempting recovery…"
_m recovered \
    "ComfyUI が復旧しました。" \
    "ComfyUI has recovered."
_m button_delete \
    "ComfyUI の画面で「接続を解除してランタイムを削除」が選択されました。" \
    "\"Disconnect and delete runtime\" was selected in ComfyUI."
_m button_disconnect \
    "ComfyUI の画面で「接続だけを解除」が選択されました。" \
    "\"Disconnect only\" was selected in ComfyUI."
_m end_deleted \
    "ランタイムはもうありません。コンピューティングユニットの消費は停止しています。" \
    "The runtime has been deleted. Compute unit usage has stopped."
_m end_disconnected \
    "接続を解除しました。ランタイムは稼働し続け、課金も継続します。再接続は start.bat、削除は stop.bat を実行してください。" \
    "Disconnected. The runtime is still running and consuming compute units. Reconnect with start.bat, or delete it with stop.bat."
_m end_stopping \
    "stop.bat がランタイムを削除しているため、トンネルを閉じました。進捗は stop.bat のウィンドウで確認できます。" \
    "Closed the tunnel because stop.bat is deleting the runtime. Check the stop.bat window for progress."

# ===== 接続先の表示 =====
_m ep_browser "ブラウザ                           : %s" "Browser                         : %s"
_m ep_desktop "Comfy Desktop の Remote Connection : %s" "Comfy Desktop Remote Connection : %s"
_m ep_models  "モデルの保存先                     : %s" "Model folder                    : %s"

# ===== up.sh =====
_m units_left \
    "残りコンピューティングユニット:" \
    "Remaining compute units:"
_m runtime_exists \
    "ランタイム %s はすでに存在します。" \
    "Runtime %s already exists."
_m runtime_creating \
    "ランタイムを作成しています: %s" \
    "Creating runtime: %s"
_m runtime_create_failed \
    "ランタイムの作成に失敗しました（GPU=%s）。空きが出るまで自動リトライする場合は、config.local.env に RETRY_UNTIL_ASSIGNED=1 を設定するか、--retry オプションを付けて実行してください。" \
    "Failed to create runtime (GPU=%s). Set RETRY_UNTIL_ASSIGNED=1 in config.local.env or pass --retry to retry automatically until a GPU is available."
_m runtime_retry_wait \
    "GPU (%s) のランタイムを確保できませんでした（試行 #%s）。%s 秒後に再試行します…（Ctrl+C で中止）" \
    "Could not allocate GPU (%s) runtime (attempt #%s). Retrying in %s seconds… (Ctrl+C to abort)"
_m runtime_assigned_after_retry \
    "試行 #%s でランタイムを確保しました。" \
    "Runtime allocated on attempt #%s."
_m gpu_mismatch_retrying \
    "割り当てられた GPU が条件と異なるため、ランタイムを削除して %s 秒後に取り直します…" \
    "Deleting mismatched runtime and retrying in %s seconds…"
_m ssh_connecting \
    "SSH で接続しています…" \
    "Connecting over SSH…"
_m gpu_line \
    "GPU: %s" \
    "GPU: %s"
_m gpu_unknown \
    "不明（取得できませんでした）" \
    "unknown"
_m gpu_mismatch \
    "期待した GPU（%s）とは異なります。" \
    "Unexpected GPU (expected %s)."
_m gpu_continue_prompt \
    "このまま続行しますか？ [y/N] " \
    "Continue anyway? [y/N] "
_m stopping_to_save \
    "コンピューティングユニットを節約するため、ランタイムを削除します。" \
    "Deleting the runtime to save compute units."
_m gpu_aborted \
    "中止しました。時間をおいて再実行するか、config.env の GPU 設定を変更してください。" \
    "Aborted. Try again later or change the GPU setting in config.env."
_m preparing \
    "ComfyUI を準備しています…" \
    "Preparing ComfyUI…"
_m waiting_start \
    "起動完了を待っています…（初回は ComfyUI の取得と依存関係のインストールのため数分かかります）" \
    "Waiting for ComfyUI to start… (the first run downloads ComfyUI and installs dependencies, which takes a few minutes)"
_m started \
    "ComfyUI が起動しました。" \
    "ComfyUI has started."

# ===== down.sh =====
_m closing_tunnel \
    "トンネルを閉じています…" \
    "Closing the tunnel…"
_m stopping_runtime \
    "ランタイム %s を削除しています…" \
    "Deleting runtime %s…"
_m runtime_already_gone \
    "ランタイム %s は見つかりませんでした（すでに削除済みです）。" \
    "Runtime %s was not found (already deleted)."
_m usage_after_stop \
    "利用状況（Active assignments: 0 であればランタイムは残っていません）:" \
    "Current usage (Active assignments: 0 confirms no runtimes remain):"

# ===== status.sh =====
_m st_runtime      "== ランタイム: %s ==" "== Runtime: %s =="
_m st_vm           "== Colab VM ==" "== Colab VM =="
_m st_ssh_fail     "SSH で接続できません" "Cannot connect over SSH"
_m st_comfy_up     "ComfyUI: 稼働中" "ComfyUI: running"
_m st_comfy_down \
    "ComfyUI: 停止中または起動中（./logs.sh で確認できます）" \
    "ComfyUI: stopped or starting (check with ./logs.sh)"
_m st_drive_on     "Google ドライブ: マウント済み" "Google Drive: mounted"
_m st_drive_off    "Google ドライブ: 未マウント" "Google Drive: not mounted"
_m st_env         "最終環境保存: %s" "Last environment save: %s"
_m st_none         "なし" "None"
_m st_tunnel       "== ローカルトンネル: %s ==" "== Local tunnel: %s =="
_m st_connected    "接続中" "Connected"
_m st_disconnected "未接続" "Not connected"
_m st_units        "== コンピューティングユニット ==" "== Compute units =="

# ===== setup-wsl.sh =====
_m sw_apt          "== apt パッケージ: ssh, curl, iproute2, tar ==" "== apt packages: ssh, curl, iproute2, tar =="
_m sw_uv           "== uv ==" "== uv =="
_m sw_colab        "== Colab CLI ==" "== Colab CLI =="
_m sw_key          "== SSH 鍵（colab ssh がこの公開鍵を VM に送信します） ==" "== SSH key (sent to the VM by colab ssh) =="
_m sw_key_exists   "既存の ~/.ssh/id_ed25519 を使用します。" "Using existing ~/.ssh/id_ed25519."
_m sw_done \
    "\nセットアップが完了しました。次の手順:\n  1. colab usage を実行して Google アカウントの認証を済ませてください（認証済みの場合は不要です）。\n     ブラウザが自動で開かない場合は、表示された URL を Windows のブラウザで開いてください。\n  2. 必要に応じて config.env を編集してください。\n  3. start.bat をダブルクリックするか、./up.sh を実行してください。\n" \
    "\nSetup complete. Next steps:\n  1. Run colab usage to sign in to your Google account (skip if already signed in).\n     If a browser does not open automatically, open the printed URL in your Windows browser.\n  2. Edit config.env if needed.\n  3. Double-click start.bat or run ./up.sh.\n"

# ===== Colab VM 側: remote-setup.sh =====
_m r_already_running \
    "ComfyUI はすでに起動しています。" \
    "ComfyUI is already running."
_m r_redo \
    "再起動します…" \
    "Restarting…"
_m r_prev_exited \
    "前回の ComfyUI は終了しています。再起動します…" \
    "The previous ComfyUI process has exited. Restarting…"
_m r_port_fail_restart \
    "ポート %s が使用中のため起動に失敗しました。再起動します…" \
    "Startup failed because port %s is in use. Restarting…"
_m r_in_progress \
    "セットアップまたは起動が進行中です。完了を待っています…" \
    "Setup or startup is already in progress. Waiting for it to finish…"
_m r_installing \
    "%s をインストールしています…" \
    "Installing %s…"
_m r_stop_old \
    "前回の ComfyUI プロセスを停止しています: %s" \
    "Stopping leftover ComfyUI processes: %s"
_m r_port_other \
    "ポート %s は ComfyUI 以外のプロセスが使用しています。そのプロセスは停止せず中止します:" \
    "Port %s is in use by a non-ComfyUI process. Aborting without stopping it:"
_m r_port_other_hint \
    "config.env の REMOTE_PORT を別の番号に変更してから再実行してください。" \
    "Change REMOTE_PORT in config.env to another port and try again."
_m r_py \
    "ComfyUI 用の Python: %s %s / PyTorch %s" \
    "Python for ComfyUI: %s %s / PyTorch %s"
_m r_tag_failed \
    "最新のリリースタグを取得できませんでした。master ブランチを使用します。" \
    "Could not fetch the latest release tag. Using the master branch."
_m r_cloning \
    "ComfyUI をクローンしています: %s %s" \
    "Cloning ComfyUI: %s %s"
_m r_comfy_version \
    "ComfyUI バージョン: %s" \
    "ComfyUI version: %s"
_m r_requirements \
    "依存関係をインストールします: %s" \
    "Installing dependencies: %s"
_m r_cloning_node \
    "カスタムノードを取得しています: %s" \
    "Cloning custom node: %s"
_m r_node_failed \
    "カスタムノード %s をインストールできませんでした。残りの準備を続行します。" \
    "Failed to install custom node %s. Continuing setup."
_m r_update_available \
    "ComfyUI の新しいバージョン %s が利用可能です（現在: %s）。update.bat または ./update.sh で更新できます。" \
    "A newer version of ComfyUI (%s) is available (current: %s). Run update.bat or ./update.sh to update."
_m r_auto_updating \
    "AUTO_UPDATE=1 が設定されているため、起動前に ComfyUI を %s に更新します。" \
    "AUTO_UPDATE=1 is set; updating ComfyUI to %s before startup."
_m r_auto_update_failed \
    "更新に失敗したため、現在のバージョンのまま起動します。" \
    "Update failed; starting ComfyUI with the current version."
_m r_sage_installing \
    "SageAttention をインストールしています: %s" \
    "Installing SageAttention: %s"
_m r_sage_enabled \
    "SageAttention を有効にして起動します。" \
    "SageAttention enabled."
_m r_sage_unavailable \
    "この環境では SageAttention を使用できなかったため、標準の Attention で起動します（詳細は上記のログを参照）。" \
    "SageAttention is unavailable in this environment; falling back to standard attention (see above for details)."
_m r_lock_timeout \
    "別のセットアップ処理が 30 分経っても完了しません。./ssh.sh で接続し、%s を保持しているプロセスを確認してください。" \
    "Another setup process has not finished after 30 minutes. Run ./ssh.sh and check which process holds %s."
_m r_env_no_drive \
    "Google ドライブがマウントされていないため、環境の復元と保存は行いません。" \
    "Google Drive is not mounted; skipping environment restore and save."
_m r_env_fresh \
    "RESTORE_ENVIRONMENT=0 が設定されているため、保存済みの環境を使わず新規作成します。" \
    "RESTORE_ENVIRONMENT=0 is set; creating a fresh environment instead of restoring."
_m r_restore_failed \
    "保存済みの環境を復元できませんでした。上記のエラー内容を確認してください。" \
    "Failed to restore the saved environment. Check the error message above."
_m r_source_incomplete \
    "ComfyUI の main.py が見つかりません。保存済みの環境が破損している可能性があります。" \
    "ComfyUI's main.py is missing. The saved environment may be corrupted."
_m r_venv \
    "ComfyUI 用の仮想環境（venv）を作成しています…" \
    "Creating virtual environment (venv) for ComfyUI…"
_m r_no_torch \
    "Colab の Python に CUDA 版の PyTorch が見つかりません。" \
    "No CUDA build of PyTorch was found in Colab's Python."
_m r_pip_check_failed \
    "pip check に失敗しました。パッケージの依存関係に不整合があります。このまま保存すると次回の復元ができなくなるため、起動を中止します。" \
    "pip check failed due to package dependency conflicts. Aborting startup to avoid saving a broken environment."
_m r_saving \
    "準備した環境を Google ドライブに保存しています…" \
    "Saving the prepared environment to Google Drive…"
_m r_save_failed \
    "環境を保存できませんでした。このまま起動を続行します。" \
    "Failed to save the environment. Continuing startup."
_m r_ledger_merge_failed \
    "ローカルから送信したモデルの台帳を統合できませんでした。このまま起動を続行します。" \
    "Failed to merge the local model ledger. Continuing startup."
_m r_lock_without_torch \
    "保存済み環境のパッケージ一覧に PyTorch がありません。前回のセットアップが途中で止まった際の記録であるため、使わずに再インストールします。" \
    "PyTorch is missing from the saved environment's package lock (likely saved during an interrupted setup). Reinstalling packages instead."
_m r_isolated \
    "ComfyUI とカスタムノードは非 root ユーザー %s で動かします。Google ドライブは models フォルダーのみ読み取り専用で公開します。" \
    "Running ComfyUI and custom nodes as non-root user %s. Only the Google Drive models folder is exposed (read-only)."
_m r_not_root \
    "root 権限ではないため、ComfyUI を別ユーザーに分けずに実行します。" \
    "Not running as root; running ComfyUI without user isolation."
_m r_drive_elsewhere \
    "Google ドライブが %s にマウントされています。ComfyUI から直接読み書きできてしまうため起動を中止します。ランタイムを作り直してください。" \
    "Google Drive is mounted at %s, where ComfyUI could read and write it directly. Aborting startup; please recreate the runtime."
_m r_private_owner \
    "%s の所有者が root ではありません。ランタイムを作り直してください。" \
    "%s is not owned by root. Please recreate the runtime."
_m r_view_failed \
    "Google ドライブの models を %s に読み取り専用でマウントできませんでした。" \
    "Failed to mount Google Drive models read-only at %s."
_m r_helper_failed \
    "モデル管理用の model_helper.py を起動できませんでした（ログ: %s）。" \
    "Failed to start model_helper.py (log: %s)."
_m r_drive_models \
    "Google ドライブのモデルを ComfyUI に追加しました: %s" \
    "Added Google Drive models to ComfyUI: %s"
_m r_started \
    "ComfyUI を起動しました（ポート %s）。" \
    "Started ComfyUI on port %s."
