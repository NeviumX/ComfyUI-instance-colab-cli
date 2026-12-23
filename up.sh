#!/usr/bin/env bash
# Colab にランタイムを作り、ComfyUI を起動して、手元のブラウザと Comfy Desktop からつなげるようにする。
# 途中で失敗しても、もう一度実行すれば済んだ手順は飛ばして続きから進む。
source "$(dirname "$0")/lib/common.sh"

parse_args() {
    local a
    for a in "$@"; do
        case "$a" in
            --retry) RETRY_UNTIL_ASSIGNED=1 ;;
            --no-retry) RETRY_UNTIL_ASSIGNED=0 ;;
        esac
    done
}

validate_retry_config() {
    case "$RETRY_UNTIL_ASSIGNED" in
        0|1) ;;
        *) die "$(msg bad_choice RETRY_UNTIL_ASSIGNED "$RETRY_UNTIL_ASSIGNED" "0 1")" ;;
    esac
    case "$ON_GPU_MISMATCH" in
        ask|stop|retry|continue) ;;
        *) die "$(msg bad_choice ON_GPU_MISMATCH "$ON_GPU_MISMATCH" "ask stop retry continue")" ;;
    esac
    [[ "$RETRY_INTERVAL_SEC" =~ ^[1-9][0-9]*$ ]] || die "$(msg bad_positive_int RETRY_INTERVAL_SEC "$RETRY_INTERVAL_SEC")"
}

check_gpu() {
    local gpu want="$EXPECT_GPU_REGEX"
    gpu="$(rssh "nvidia-smi --query-gpu=name,memory.total --format=csv,noheader" 2>/dev/null | head -n 1 || true)"
    log "$(msg gpu_line "${gpu:-$(msg gpu_unknown)}")"
    # 空なら GPU の種類名で判定する。G4 は表示名が分からないので確かめない
    if [[ -z "$want" ]]; then
        [[ "$GPU" == G4 ]] && return 0
        want="$GPU"
    fi
    [[ "$gpu" =~ $want ]] && return 0

    warn "$(msg gpu_mismatch "$want")"
    local ans
    case "$ON_GPU_MISMATCH" in
        continue) return 0 ;;
        retry)
            warn "$(msg gpu_mismatch_retrying "$RETRY_INTERVAL_SEC")"
            stop_master
            colab stop -s "$COLAB_SESSION" || true
            return 2
            ;;
        stop) ans=n ;;
        *) read -r -p "$(msg gpu_continue_prompt)" ans || ans=n ;;
    esac
    [[ "$ans" =~ ^[yY] ]] && return 0

    log "$(msg stopping_to_save)"
    stop_master
    colab stop -s "$COLAB_SESSION" || true
    die "$(msg gpu_aborted)"
}

# ランタイムを作成（または既存を再利用）し、SSH 接続と GPU 確認まで完了させる。
# RETRY_UNTIL_ASSIGNED=1 のときは GPU を確保できるまで RETRY_INTERVAL_SEC 間隔で繰り返す。
ensure_runtime() {
    local new_args=(-s "$COLAB_SESSION" --gpu "$GPU")
    [[ "$HIGH_MEM" == 1 ]] && new_args+=(--high-mem)

    local attempt=0 out rc gpu_rc
    while true; do
        if session_exists; then
            log "$(msg runtime_exists "$COLAB_SESSION")"
        else
            attempt=$((attempt + 1))
            # 前のランタイムへの共有 SSH 接続が残っていたら閉じる
            stop_master
            if (( attempt == 1 )); then
                log "$(msg runtime_creating "colab new ${new_args[*]}")"
            fi
            rc=0
            out="$(colab new "${new_args[@]}" 2>&1)" || rc=$?
            # Ctrl+C 等のシグナル終了は即座に抜ける
            if (( rc >= 128 )); then
                exit "$rc"
            fi
            if (( rc != 0 )); then
                if [[ -n "${out//[[:space:]]/}" ]]; then
                    printf '%s\n' "$out" | tail -n 5 | sed 's/^/    /' >&2
                fi
                if [[ "$RETRY_UNTIL_ASSIGNED" != 1 ]]; then
                    die "$(msg runtime_create_failed "$GPU")"
                fi
                warn "$(msg runtime_retry_wait "$GPU" "$attempt" "$RETRY_INTERVAL_SEC")"
                sleep "$RETRY_INTERVAL_SEC"
                continue
            fi
            if [[ -n "${out//[[:space:]]/}" ]]; then
                printf '%s\n' "$out"
            fi
            if (( attempt > 1 )); then
                log "$(msg runtime_assigned_after_retry "$attempt")"
            fi
        fi

        log "$(msg ssh_connecting)"
        wait_ssh
        gpu_rc=0
        check_gpu || gpu_rc=$?
        if (( gpu_rc == 2 )); then
            sleep "$RETRY_INTERVAL_SEC"
            continue
        fi
        return "$gpu_rc"
    done
}

main() {
    parse_args "$@"
    validate_retry_config
    require_cmds colab ssh curl ss tar
    rm -f "$STOPPING_FILE"

    log "$(msg units_left)"
    colab usage 2>/dev/null | sed 's/^/    /' || true

    # 1. ランタイム・SSH・GPU
    ensure_runtime

    # 3. Google ドライブ。Drive API を使うなら、そのトークンも送る
    ensure_drive
    ensure_drive_api

    # 4. ComfyUI の準備と起動。VM 上の tmux で動かす
    log "$(msg preparing)"
    remote_start 0

    # 5. 起動完了を待つ。落ちたら Colab 側で自動でやり直す
    log "$(msg waiting_start)"
    wait_healthy
    log "$(msg started)"

    # 6. トンネル → ブラウザ。トンネルを保っている間、停止ボタンを見張る
    run_tunnel_foreground
}

main "$@"
