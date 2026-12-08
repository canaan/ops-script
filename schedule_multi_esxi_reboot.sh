#!/bin/bash

# --- 設定項目 ---
# 全6台のESXiホストIP一覧
#ESXI_HOSTS=(
#  "192.168.0.205"
#  "192.168.0.206"
#  "192.168.0.207"
#  "192.168.0.208"
#  "192.168.0.209"
#  "192.168.0.204"
#)
DEFAULT_HOSTS_FILE="hosts.txt"
ESXI_USER="root"
WAIT_MINUTES=3   # ゲストOSのシャットダウン完了を待つ時間（分）

# --- 引数チェック ---
if [ -z "$1" ]; then
  echo "使用方法: $0 \"YYYY-MM-DD HH:MM\""
  echo "例: $0 \"2026-12-05 23:00\""
  exit 1
fi

TARGET_TIME="$1"
TARGET_EPOCH=$(date -d "$TARGET_TIME" +%s 2>/dev/null)

if [ -z "$TARGET_EPOCH" ]; then
  echo "エラー: 日時フォーマットが不正です。\"YYYY-MM-DD HH:MM\" で指定してください。"
  exit 1
fi

CURRENT_EPOCH=$(date +%s)
SLEEP_SECONDS=$((TARGET_EPOCH - CURRENT_EPOCH))

if [ $SLEEP_SECONDS -le 0 ]; then
  echo "エラー: 指定日時は過去または現在時刻です。"
  exit 1
fi

echo "=================================================="
echo "【予約完了】ESXi 一括reboot"
echo "対象ホスト: ${ESXI_HOSTS[*]}"
echo "予約日時  : $TARGET_TIME"
echo "残り待機  : $((SLEEP_SECONDS / 3600)) 時間 $(( (SLEEP_SECONDS % 3600) / 60 )) 分 ($SLEEP_SECONDS 秒)"
echo "※ キャンセルするには Ctrl+C を押してください。"
echo "=================================================="

# 指定時間まで待機
sleep $SLEEP_SECONDS

echo "指定時間になりました。すべての ESXi ホストへタスクを並列投入します..."

# 各 ESXi に対して並列でバックグラウンドタスク（nohup）を投入
for host in "${ESXI_HOSTS[@]}"; do
    (
      echo "[$host] へシャットダウンタスクを投入中..."
      ssh -o LogLevel=ERROR -o StrictHostKeyChecking=no "${ESXI_USER}@${host}" "cat << 'EOF' > /tmp/do_shutdown.sh
#!/bin/sh
# 1. 稼働中の全VMへ安全なシャットダウン信号（Guest Shutdown）を送信
for vmid in \$(vim-cmd vmsvc/getallvms | awk 'NR>1 {print \$1}' | grep -E '^[0-9]+\$'); do
    vim-cmd vmsvc/power.shutdown \$vmid >/dev/null 2>&1 || true
done

# 2. ゲストOSのシャットダウン完了を待機
sleep $((WAIT_MINUTES * 60))

# 3. ESXiをメンテナンスモードに移行
esxcli system maintenanceMode set --enable true

# 4. ESXiホストの電源をオフ
esxcli system shutdown reboot --reason 'Automated Multi-Host Scheduled Shutdown'
#esxcli system shutdown poweroff --reason 'Automated Multi-Host Scheduled Shutdown'
EOF
chmod +x /tmp/do_shutdown.sh
nohup /tmp/do_shutdown.sh >/dev/null 2>&1 &
"
      echo "[$host] タスク投入完了"
    ) &
done

# すべてのSSH投入コマンドの終了を待機
wait

echo "すべての ESXi ホストへのタスク投入が完了しました。間もなく各ホストの停止処理が進みます。"
