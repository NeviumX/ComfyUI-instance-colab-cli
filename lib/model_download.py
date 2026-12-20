"""Colab VM 上で、Hugging Face と Civitai のモデルをダウンロードする。root で動く。

ComfyUI の画面からは root の model_helper.py がこのファイルの download を呼び、ターミナルからは model-download.sh が
ssh 越しに起動する。トークンを root だけが持つため、ComfyUI のプロセスからは呼ばない。

    python3 model_download.py folders --models DIR [--drive-models DIR]
    python3 model_download.py download --models DIR [--drive-models DIR] --state DIR
                                       --url URL --folder NAME [--filename NAME] [--to-drive | --drive-later]
                                       [--ledger FILE [--ledger-mirror FILE] | --runtime-only-file FILE]
                                       [--tokens-file FILE | --tokens-stdin] [--progress-file FILE] [--bar]

ランタイムの models に .part として書き、書き終えてから正しい名前にする。SHA256 は計算して表示する。
models は ComfyUI の利用者のものなので、model_sources.AppTree でリンクをたどらずに書き、できたファイルはその利用者に渡す。
--to-drive なら、続けて Google ドライブにもコピーする。
--drive-later は、ドライブに置けるかだけを確かめてコピーはしない。model_helper.py が、ダウンロードの後にバックグラウンドでコピーする。
ランタイムのディスクに先に書くので、ComfyUI ではすぐに使える。ドライブへの書き込みは遅いことがあるため、この順にしている。
--ledger があれば、保存先とダウンロード元を台帳に記録し、--ledger-mirror の写しも書き直す。
台帳にあるモデルは、次のランタイムでも ComfyUI の一覧に出る。
--ledger が無ければ --runtime-only-file に記録し、Manager などのモデルと違ってドライブへ自動では写さない。
"""

import argparse
import fcntl
import hashlib
import ipaddress
import json
import os
from pathlib import Path, PurePosixPath
import re
import signal
import socket
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.parse import parse_qs, quote, unquote, urljoin, urlsplit
import urllib.request

TEXTS = {
    "ja": {
        "unsupported_url": "Hugging Face または Civitai の URL を指定してください。",
        "hf_url": "Hugging Face はファイルページの URL を指定してください（例: https://huggingface.co/<作者>/<リポジトリ>/blob/main/<ファイル>）。",
        "civitai_url": "Civitai はバージョンを選択したモデルページの URL、またはダウンロード URL を指定してください。",
        "bad_folder": "保存先フォルダー名が正しくありません: {folder}",
        "bad_filename": "ファイル名にフォルダーパスは含められません: {name}",
        "not_https": "HTTPS 以外のリダイレクト先には接続しません。",
        "private": "内部アドレスへのリダイレクトには接続しません。",
        "unresolved": "ホスト名を解決できませんでした: {host}",
        "too_many_redirects": "リダイレクト回数が上限を超えました。",
        "http_error": "ダウンロードに失敗しました（HTTP {status}）。{hint}",
        "hint_auth": "認証が必要なモデルの場合は、config.local.env に {token} を設定してください。",
        "not_a_model": "モデルファイルではなく Web ページが返されました。URL を確認してください（認証が必要なモデルの可能性もあります）。",
        "empty": "ダウンロードしたファイルが空でした。",
        "no_filename": "ファイル名を特定できませんでした。ファイル名を手動で指定してください。",
        "exists": "同名のファイルがすでに存在するため、上書きしません: {path}",
        "no_space": "ランタイムのディスク空き容量が不足しています（必要: {need}、空き: {free}）。",
        "busy": "別のダウンロードが進行中です。完了してから再度実行してください。",
        "no_drive": "Google ドライブがマウントされていないため、ドライブには保存できません。",
        "connection": "接続できませんでした: {reason}",
        "cancelled": "ダウンロードを中止しました。",
        "downloading": "ダウンロード中",
        "copying": "Google ドライブにコピー中",
        "saved_runtime": "ランタイムに保存しました: {path}",
        "saved_drive": "ランタイムと Google ドライブに保存しました: {path}",
        "saved_drive_later": "ランタイムに保存しました: {path}。Google ドライブへはバックグラウンドでコピーし、完了すると画面右下に通知します。",
        "refresh": "ComfyUI の画面で R キーを押すと、モデル一覧に反映されます。",
    },
    "en": {
        "unsupported_url": "Please provide a Hugging Face or Civitai URL.",
        "hf_url": "For Hugging Face, provide a file page URL (e.g. https://huggingface.co/<owner>/<repo>/blob/main/<file>).",
        "civitai_url": "For Civitai, provide a model page URL with a version selected, or a direct download URL.",
        "bad_folder": "Invalid destination folder name: {folder}",
        "bad_filename": "File name cannot contain a folder path: {name}",
        "not_https": "Refused to follow a redirect to a non-HTTPS URL.",
        "private": "Refused to follow a redirect to a private or internal address.",
        "unresolved": "Could not resolve hostname: {host}",
        "too_many_redirects": "Too many redirects.",
        "http_error": "Download failed (HTTP {status}).{hint}",
        "hint_auth": " If the model requires authentication, set {token} in config.local.env.",
        "not_a_model": "Received a web page instead of a model file. Check the URL (the model may require authentication).",
        "empty": "The downloaded file was empty.",
        "no_filename": "Could not determine the file name. Please specify one manually.",
        "exists": "A file with the same name already exists and will not be overwritten: {path}",
        "no_space": "Not enough free disk space on the runtime (needed: {need}, free: {free}).",
        "busy": "Another download is in progress. Please try again after it finishes.",
        "no_drive": "Google Drive is not mounted, so saving to Drive is unavailable.",
        "connection": "Connection failed: {reason}",
        "cancelled": "Download cancelled.",
        "downloading": "Downloading",
        "copying": "Copying to Google Drive",
        "saved_runtime": "Saved to runtime: {path}",
        "saved_drive": "Saved to runtime and Google Drive: {path}",
        "saved_drive_later": "Saved to runtime: {path}. Copying to Google Drive in the background; progress is shown at the bottom right.",
        "refresh": "Press R in ComfyUI to refresh the model lists.",
    },
}


def t(key, **values):
    lang = "ja" if os.environ.get("MSG_LANG", os.environ.get("COMFY_COLAB_CLI_LANG")) == "ja" else "en"
    return TEXTS[lang][key].format(**values)


class Failure(Exception):
    """利用者に見せる理由のある失敗。"""


def size_text(n):
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return f"{n:.0f} {unit}" if unit == "B" else f"{n:.1f} {unit}"
        n /= 1024
    return f"{n:.1f} TB"


# ---- URL ----

def parse_model_url(url):
    """ブラウザからコピーした URL から、ダウンロードの URL と、分かればファイル名を返す。"""
    parsed = urlsplit(url.strip())
    parts = [unquote(part) for part in parsed.path.split("/") if part]
    host = (parsed.hostname or "").removeprefix("www.")
    if parsed.scheme == "https" and host == "huggingface.co":
        if len(parts) < 5 or parts[2] not in {"resolve", "blob"} or not re.fullmatch(r"[A-Za-z0-9_.-]+", parts[0] + parts[1]):
            raise Failure(t("hf_url"))
        file = "/".join(parts[4:])
        if any(p in {"", ".", ".."} for p in parts[4:]):
            raise Failure(t("hf_url"))
        return (f"https://huggingface.co/{parts[0]}/{parts[1]}/resolve/{quote(parts[3], safe='')}/{quote(file, safe='/')}",
                parts[-1], "HF_TOKEN")
    if parsed.scheme == "https" and host == "civitai.com":
        version = parse_qs(parsed.query).get("modelVersionId", [""])[0]
        if parts[:3] == ["api", "download", "models"] and len(parts) == 4:
            version = parts[3]
        elif parts[:1] != ["models"] or not version:
            raise Failure(t("civitai_url"))
        if not re.fullmatch(r"[1-9][0-9]*", version):
            raise Failure(t("civitai_url"))
        return "https://civitai.com/api/download/models/" + version, "", "CIVITAI_TOKEN"
    raise Failure(t("unsupported_url"))


def page_url(url):
    """台帳にダウンロード元として残す URL。貼り付けた URL のうち、ページを示す部分だけを残す。
    台帳の写しは ComfyUI の利用者も読めるので、Civitai の ?token= のようなクエリや、URL に書いた利用者名とパスワードは残さない。
    Civitai のモデルのページはバージョンを modelVersionId で示すので、クエリはそれだけを残す。"""
    parsed = urlsplit(url.strip())
    version = parse_qs(parsed.query).get("modelVersionId", [""])[0]
    query = "modelVersionId=" + version if re.fullmatch(r"[1-9][0-9]*", version) else ""
    return parsed._replace(netloc=parsed.netloc.rpartition("@")[2], query=query, fragment="").geturl()


def checked_https(url):
    parsed = urlsplit(url)
    if parsed.scheme != "https" or not parsed.hostname or parsed.username or parsed.password or parsed.port not in {None, 443}:
        raise Failure(t("not_https"))
    if parsed.hostname in {"localhost", "metadata.google.internal"}:
        raise Failure(t("private"))
    try:
        addresses = {ipaddress.ip_address(parsed.hostname)}
    except ValueError:
        # 公開されていそうな名前でも、VM の内部のサービスを指していることがある
        try:
            found = socket.getaddrinfo(parsed.hostname, 443, type=socket.SOCK_STREAM)
        except OSError:
            raise Failure(t("unresolved", host=parsed.hostname)) from None
        addresses = {ipaddress.ip_address(item[4][0].split("%")[0]) for item in found}
    if any(not ip.is_global for ip in addresses):
        raise Failure(t("private"))
    return parsed


def served_filename(headers):
    """応答が示すファイル名。普通の名前でなければ空。"""
    from email.message import EmailMessage
    message = EmailMessage()
    try:
        message["Content-Disposition"] = headers.get("Content-Disposition") or "attachment"
        name = message.get_filename() or ""
    except (ValueError, TypeError, LookupError):
        return ""
    name = name.replace("\\", "/").rsplit("/", 1)[-1]
    return name if re.fullmatch(r"[^\x00-\x1f:/]{1,200}", name) and not name.startswith(".") else ""


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


# 環境変数のプロキシや .netrc は使わず、転送は自分でたどる
_OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}), _NoRedirect())


def open_download(url, token, seen=None):
    """転送をたどってダウンロードの応答を返す。トークンは最初の接続先にだけ送る。
    seen を渡すと、途中の応答が示した Hugging Face のコミットを "commit" に入れる。"""
    first_host = checked_https(url).hostname
    current = url
    for _ in range(11):
        parsed = checked_https(current)
        request = urllib.request.Request(current, headers={"User-Agent": "comfyui-instance-colab-cli/1"})
        if token and parsed.hostname == first_host:
            request.add_header("Authorization", "Bearer " + token)
        try:
            response = _OPENER.open(request, timeout=60)
        except HTTPError as error:
            if error.code in {301, 302, 303, 307, 308}:
                commit = error.headers.get("X-Repo-Commit") or ""
                if seen is not None and re.fullmatch(r"[0-9a-f]{40}", commit):
                    seen.setdefault("commit", commit)
                location = error.headers.get("Location")
                error.close()
                if not location:
                    raise Failure(t("too_many_redirects")) from None
                current = urljoin(current, location)
                continue
            raise
        commit = response.headers.get("X-Repo-Commit") or ""
        if seen is not None and re.fullmatch(r"[0-9a-f]{40}", commit):
            seen.setdefault("commit", commit)
        content_type = (response.headers.get("Content-Type") or "").lower()
        if "text/html" in content_type or "application/json" in content_type:
            response.close()
            raise Failure(t("not_a_model"))
        return response
    raise Failure(t("too_many_redirects"))


# ---- 保存先 ----

def safe_folder(folder):
    value = folder.strip().strip("/")
    p = PurePosixPath(value)
    if (not value or "\\" in value or ":" in value or "\x00" in value or p.is_absolute()
            or any(x in {"", ".", ".."} for x in value.split("/")) or value.startswith(".")):
        raise Failure(t("bad_folder", folder=folder))
    return value


def safe_filename(name):
    if "/" in name or "\\" in name:
        raise Failure(t("bad_filename", name=name))
    if not re.fullmatch(r"[^\x00-\x1f:]{1,200}", name) or name.startswith("."):
        raise Failure(t("bad_filename", name=name))
    return name


def folders(models, drive_models):
    """選べるモデルのフォルダー。ランタイムと Drive の両方にあるものを合わせる。"""
    names = set()
    for root in (models, drive_models):
        if root and root.is_dir():
            names |= {d.name for d in root.iterdir() if d.is_dir() and not d.name.startswith(".")}
    return sorted(names)


# ---- 進み具合 ----

class Progress:
    """進み具合を、画面用のファイルと、ターミナル用の 1 行のバーに出す。
    バーはメッセージと同じ標準出力に書く。ssh 越しだと標準出力と標準エラーは別々に届き、順番が入れ替わるため。"""

    def __init__(self, path, bar, name, sink=None):
        self.path, self.bar, self.name, self.sink = path, bar, name, sink
        self.started = self.last = time.monotonic()
        self.phase, self.done, self.total = "download", 0, 0
        self.saved = ""

    def write(self, state, message="", force=False):
        now = time.monotonic()
        if not force and now - self.last < 0.5:
            return
        self.last = now
        speed = self.done / max(now - self.started, 0.001)
        if self.path:
            data = {"state": state, "phase": self.phase, "name": self.name, "received": self.done,
                    "total": self.total, "speed": speed, "message": message}
            if state == "done" and self.saved:
                data["path"] = self.saved  # models から見た保存先
            temporary = self.path.with_suffix(".tmp")
            temporary.write_text(json.dumps(data))
            os.replace(temporary, self.path)
        if self.sink:
            # root の model_helper.py が、ComfyUI のノードへ送る。送れなければ中止として扱う
            data = {"state": state, "phase": self.phase, "name": self.name, "received": self.done,
                    "total": self.total, "speed": speed, "message": message}
            if state == "done" and self.saved:
                data["path"] = self.saved
            self.sink(data)
        if self.bar and state == "running":
            label = t("downloading") if self.phase == "download" else t("copying")
            if self.total:
                filled = int(30 * self.done / self.total)
                line = (f"{label} [{'#' * filled}{'.' * (30 - filled)}] {self.done * 100 / self.total:5.1f}% "
                        f"{size_text(self.done)} / {size_text(self.total)} {size_text(speed)}/s")
            else:
                line = f"{label} {size_text(self.done)} {size_text(speed)}/s"
            sys.stdout.write("\r" + line + " " * 4)
            sys.stdout.flush()

    def end_line(self):
        """バーの最後の状態を書いてから改行する。速く終わると、途中の表示が 0% のまま残るため。"""
        if self.bar and self.done:
            self.write("running", force=True)
            sys.stdout.write("\n")

    def start(self, phase, total):
        if self.phase != phase:
            self.end_line()
        self.phase, self.done, self.total = phase, 0, total
        self.started = time.monotonic()
        self.write("running", force=True)

    def advance(self, amount):
        self.done += amount
        self.write("running")

    def finish(self, state, message):
        if state == "done":
            self.end_line()
        elif self.bar and self.done:
            sys.stdout.write("\n")
        self.write(state, message, force=True)


# ---- ダウンロード ----

def pinned_url(url, commit):
    """Hugging Face の URL を、ダウンロードしたときのコミットに固定する。後で同じ中身を取り直せるようにするため。"""
    if not commit:
        return url
    parsed = urlsplit(url)
    parts = parsed.path.split("/")
    if parsed.hostname == "huggingface.co" and len(parts) > 5 and parts[3] == "resolve":
        parts[4] = commit
        return parsed._replace(path="/".join(parts)).geturl()
    return url


def _tree(models):
    """ランタイムの models。ComfyUI を root ではない利用者で動かすときは、作ったファイルをその利用者に渡す。"""
    import app_user  # 同じフォルダーにある
    import model_sources
    return model_sources.AppTree(models, app_user.app_ids())


class _CopyProgress:
    """model_sources.copy_to_drive の進み具合を、ダウンロードと同じバーと画面に出す。"""

    def __init__(self, progress):
        self.progress = progress

    def start(self, source, total):
        self.progress.start("copy", total)

    def advance(self, amount):
        self.progress.advance(amount)


def download(args, tokens, progress):
    import model_sources  # 同じフォルダーにある
    url, suggested, token_name = parse_model_url(args.url)
    folder = safe_folder(args.folder)
    given = args.filename.strip() or suggested
    name = safe_filename(given) if given else ""
    tree = _tree(Path(args.models))
    drive_models = Path(args.drive_models) if args.drive_models else None
    to_drive = args.to_drive or args.drive_later
    if to_drive and not (drive_models and drive_models.parent.is_dir()):
        raise Failure(t("no_drive"))

    def check_free(target_name):
        key = f"{folder}/{target_name}"
        if not model_sources.valid_key(key):
            raise Failure(t("bad_filename", name=target_name))
        if tree.exists(key) or (to_drive and (drive_models / key).exists()):
            raise Failure(t("exists", path=key))
        return key

    if name:
        check_free(name)
    seen = {}
    try:
        response = open_download(url, tokens.get(token_name, ""), seen)
    except HTTPError as error:
        hint = t("hint_auth", token=token_name) if error.code in {401, 403} and not tokens.get(token_name) else ""
        raise Failure(t("http_error", status=error.code, hint=hint)) from None
    except URLError as error:
        raise Failure(t("connection", reason=error.reason)) from None
    with response:
        length = response.headers.get("Content-Length", "")
        total = int(length) if length.isdigit() else 0
        name = name or served_filename(response.headers)
        if not name:
            raise Failure(t("no_filename"))
        progress.name = name
        relative = check_free(name)
        try:
            free = tree.free(folder.split("/"))
        except model_sources.Failure as failure:
            raise Failure(str(failure)) from None
        if total and total + 1024 ** 3 > free:
            raise Failure(t("no_space", need=size_text(total), free=size_text(free)))
        digest = hashlib.sha256()
        written = 0
        progress.start("download", total)
        new = tree.create(relative)
        try:
            for chunk in iter(lambda: response.read(4 * 1024 * 1024), b""):
                model_sources.write_all(new.fd, chunk)
                digest.update(chunk)
                written += len(chunk)
                progress.advance(len(chunk))
            if not written:
                raise Failure(t("empty"))
            try:
                new.commit()
            except FileExistsError:
                raise Failure(t("exists", path=relative)) from None
        finally:
            new.discard()
    progress.saved = relative
    state = Path(args.state or args.models)
    if args.ledger:
        model_sources.Ledger(args.ledger, state / "ledger.lock", args.ledger_mirror or None).record(
            relative, pinned_url(url, seen.get("commit", "")), page_url(args.url), digest.hexdigest(), written)
    elif args.runtime_only_file:
        # 台帳に記録しないモデルは、Manager などのモデルと区別して、ドライブへ自動で写さない
        model_sources.add_runtime_only(args.runtime_only_file, relative, state / "runtime-only.lock")
    if args.to_drive:
        try:
            copied = model_sources.copy_to_drive(tree, relative, drive_models / relative, _CopyProgress(progress), written)
        except model_sources.Failure as failure:
            raise Failure(str(failure)) from None
        if not copied:
            raise Failure(t("exists", path=relative))
        return t("saved_drive", path=relative) + " SHA256: " + digest.hexdigest()
    if args.drive_later:
        return t("saved_drive_later", path=relative) + " SHA256: " + digest.hexdigest()
    return t("saved_runtime", path=relative) + " SHA256: " + digest.hexdigest()


def parse_args(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=["folders", "download"])
    parser.add_argument("--models", required=True)
    parser.add_argument("--drive-models", default="")
    parser.add_argument("--state", default="")
    parser.add_argument("--url", default="")
    parser.add_argument("--folder", default="")
    parser.add_argument("--filename", default="")
    parser.add_argument("--to-drive", action="store_true")
    parser.add_argument("--drive-later", action="store_true")
    parser.add_argument("--ledger", default="")
    parser.add_argument("--ledger-mirror", default="")
    parser.add_argument("--runtime-only-file", default="")
    parser.add_argument("--tokens-file", default="")
    parser.add_argument("--tokens-stdin", action="store_true")
    parser.add_argument("--progress-file", default="")
    parser.add_argument("--bar", action="store_true")
    return parser.parse_args(argv)


def main():
    args = parse_args()

    drive_models = Path(args.drive_models) if args.drive_models else None
    if args.command == "folders":
        print(json.dumps({"folders": folders(Path(args.models), drive_models),
                          "drive": bool(drive_models and drive_models.parent.is_dir())}))
        return 0

    tokens = {}
    try:
        if args.tokens_stdin:
            tokens = json.loads(sys.stdin.read() or "{}")
        elif args.tokens_file and Path(args.tokens_file).exists():
            tokens = json.loads(Path(args.tokens_file).read_text())
    except ValueError:
        tokens = {}
    progress = Progress(Path(args.progress_file) if args.progress_file else None, args.bar, "")
    report = sys.stdout if args.bar else sys.stderr

    # 中止されたら、書きかけのファイルを消してから終わる
    def stop(signum, frame):
        raise KeyboardInterrupt
    signal.signal(signal.SIGTERM, stop)

    state = Path(args.state or args.models)
    state.mkdir(parents=True, exist_ok=True)
    with (state / "download.lock").open("w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            progress.finish("failed", t("busy"))
            print(t("busy"), file=report)
            return 4
        try:
            message = download(args, tokens, progress)
        except Failure as failure:
            progress.finish("failed", str(failure))
            print(failure, file=report)
            return 1
        except KeyboardInterrupt:
            progress.finish("cancelled", t("cancelled"))
            print(t("cancelled"), file=report)
            return 130
        except Exception as failure:  # 想定していない失敗も、画面には理由を出す
            progress.finish("failed", f"{type(failure).__name__}: {failure}")
            print(f"{type(failure).__name__}: {failure}", file=report)
            return 1
        progress.finish("done", message + " " + t("refresh"))
        print(message)
        print(t("refresh"))
        return 0


if __name__ == "__main__":
    sys.exit(main())
