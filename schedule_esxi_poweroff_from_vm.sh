#!/bin/bash

# --- 設定項目 ---
ESXI_HOST="192.168.0.205"       # ESXiのIPアドレス
ESXI_USER="root"                # SSHユーザー
WAIT_MINUTES=3                  # 全VM停止待ち時間（分）

if [ -z "$1" ]; then
  echo "使用方法: $0 \"YYYY-MM-DD HH:MM\""
  echo "例: $0 \"2026-12-05 23:00\""
  exit 1
fi

TARGET_TIME="$1"
TARGET_EPOCH=$(date -d "$TARGET_TIME" +%s 2>/dev/null)
CURRENT_EPOCH=$(date +%s)
SLEEP_SECONDS=$((TARGET_EPOCH - CURRENT_EPOCH))

if [ $SLEEP_SECONDS -le 0 ]; then
  echo "エラー: 指定日時は過去または現在時刻です。"
  exit 1
fi

echo "予約完了: $TARGET_TIME に ESXi ($ESXI_HOST) のシャットダウンを開始します。"
sleep $SLEEP_SECONDS

echo "指定時間になりました。ESXiへバックグラウンドタスクを投入します..."

# ESXi上にスクリプトを作成し、nohup でバックグラウンド実行
ssh -o LogLevel=ERROR -o StrictHostKeyChecking=no "${ESXI_USER}@${ESXI_HOST}" "cat << 'EOF' > /tmp/do_shutdown.sh
#!/bin/sh
# 1. 全VMへシャットダウン信号送信（管理VM含む）
for vmid in \$(vim-cmd vmsvc/getallvms | awk 'NR>1 {print \$1}' | grep -E '^[0-9]+\$'); do
    vim-cmd vmsvc/power.shutdown \$vmid >/dev/null 2>&1 || true
done

# 2. ゲストOSが終了するまで指定時間待機
sleep $((WAIT_MINUTES * 60))

# 3. メンテナンスモード移行
esxcli system maintenanceMode set --enable true

# 4. ESXi電源OFF
esxcli system shutdown poweroff --reason 'TEST'
#esxcli system shutdown poweroff --reason 'Scheduled Auto Shutdown'
EOF
chmod +x /tmp/do_shutdown.sh
nohup /tmp/do_shutdown.sh >/dev/null 2>&1 &
"

echo "ESXi側で独立したシャットダウン処理が開始されました。この管理VMも間もなく停止します。"
