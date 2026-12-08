#!/bin/bash

# crontab -l
# 0 3 * * * /usr/local/bin/auto_update.sh
# @reboot mkdir -p /var/log/auto_update && echo "=== [BOOT] $(date '+%Y-%m-%d %H:%M:%S'): システムが起動・再起動完了しました ===" >> /var/log/auto_update/auto_update_$(date +\%Y\%m\%d).log


set -e

# ログ保存用ディレクトリとファイルの設定
LOG_DIR="/var/log/auto_update"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/auto_update_$(date +%Y%m%d).log"

# スクリプト内のすべての出力を日付別ログファイルへリダイレクト
exec >> "$LOG_FILE" 2>&1

echo "=== 処理開始: $(date '+%Y-%m-%d %H:%M:%S') ==="

# 90日（約3ヶ月）経過した古いログファイルを自動削除
find "$LOG_DIR" -type f -name "auto_update_*.log" -mtime +90 -delete

# パッケージ更新時の対話型プロンプトを無効化
export DEBIAN_FRONTEND=noninteractive

# パッケージ情報の更新・アップグレード・不要パッケージの完全削除
apt-get update
apt-get dist-upgrade -y
apt-get autoremove --purge -y

# 2週間に1回（偶数週の日曜日）のみ再起動を実行
WEEK_NUM=$(date +%V)
DAY_OF_WEEK=$(date +%u)

if [ $((10#$WEEK_NUM % 2)) -eq 0 ] && [ "$DAY_OF_WEEK" -eq 7 ]; then
    echo "=== [REBOOT] $(date '+%Y-%m-%d %H:%M:%S'): 自動更新に伴う再起動を実行します ==="
    # ログをディスクへ物理的に即時書き込み
    sync
    /sbin/shutdown -r now
fi

echo "=== 処理完了: $(date '+%Y-%m-%d %H:%M:%S') ==="
