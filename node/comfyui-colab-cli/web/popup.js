// comfyui-instance-colab-cli: 「モデル」と「停止」のダイアログを、押したボタンの下に右端をそろえて開く。
// ダイアログの外を押したら閉じる。ComfyUI の画面の CSS は dialog の margin を 0 にするので、
// ブラウザーの既定の中央寄せには頼らず、開くたびに位置を決める。

const GAP = 6;     // ボタンとダイアログの間
const EDGE = 12;   // 画面の下端との間

// dialog を button の下に置く。canClose が false を返す間は、外を押しても閉じない
export function anchorPopup(dialog, button, canClose = () => true) {
  const place = () => {
    const rect = button.getBoundingClientRect();
    const top = Math.round(rect.bottom + GAP);
    const right = Math.max(EDGE, Math.round(document.documentElement.clientWidth - rect.right));
    Object.assign(dialog.style, {
      position: "fixed", margin: "0", inset: "auto", top: `${top}px`, right: `${right}px`,
      maxHeight: `calc(100vh - ${top + EDGE}px)`, overflow: "auto",
    });
  };
  const open = () => {
    place();
    if (!dialog.open) dialog.showModal();
  };
  window.addEventListener("resize", () => { if (dialog.open) place(); });

  // モーダルの外を押すと、イベントは dialog 自身に届く。押し始めと離した位置の両方が外のときだけ閉じる。
  // 入力欄で文字を選びながら外まで引いたときに閉じないようにするため
  const outside = (event) => {
    if (event.target !== dialog) return false;
    const rect = dialog.getBoundingClientRect();
    return event.clientX < rect.left || event.clientX > rect.right || event.clientY < rect.top || event.clientY > rect.bottom;
  };
  let pressedOutside = false;
  dialog.addEventListener("pointerdown", (event) => { pressedOutside = outside(event); });
  dialog.addEventListener("click", (event) => {
    if (pressedOutside && outside(event) && canClose()) dialog.close();
    pressedOutside = false;
  });
  return open;
}
