#!/bin/bash
# record_demo.sh — 录制真实交互终端会话为 asciinema cast（模拟真人逐字符敲键）
#
# 用法: record_demo.sh <cast路径> <命令文件> [启动命令]
#   启动命令: 录制开始后键入的首条命令，如 "ssh 靶机"、"docker exec -it c1 bash"；留空则直接用本地 shell。
#   命令文件: 每行一条要键入的命令；行首 "@<秒> " 指定该命令输出后的等待秒数（默认 3）；# 开头为注释行。
# 依赖: 本地 asciinema、tmux；启动命令所需的免密 ssh / 容器访问权限。
set -u
CAST=${1:?usage: record_demo.sh <cast> <commands-file> [bootstrap-cmd]}
CMDS=${2:?missing commands file}
BOOT=${3:-}

command -v asciinema >/dev/null || { echo "ERROR: asciinema not found locally" >&2; exit 1; }
command -v tmux     >/dev/null || { echo "ERROR: tmux not found locally" >&2;     exit 1; }
[ -f "$CMDS" ] || { echo "ERROR: commands file not found: $CMDS" >&2; exit 1; }
mkdir -p "$(dirname "$CAST")"

SESSION="vulnrec$$"
tmux kill-session -t "$SESSION" 2>/dev/null
tmux new-session -d -s "$SESSION" -x 200 -y 50
tmux send-keys -t "$SESSION" "asciinema rec -i 2 --overwrite '$CAST'" Enter
sleep 2

type_line() {
    local text=$1 i ch
    for ((i = 0; i < ${#text}; i++)); do
        ch=${text:i:1}
        case "$ch" in
            ';') tmux send-keys -t "$SESSION" -l -- '\;' ;;
            *)   tmux send-keys -t "$SESSION" -l -- "$ch" ;;
        esac
        sleep "$(printf '0.%02d' $((RANDOM % 9 + 3)))"
    done
    tmux send-keys -t "$SESSION" Enter
}

if [ -n "$BOOT" ]; then
    type_line "$BOOT"
    sleep 6
fi

while IFS= read -r line || [ -n "$line" ]; do
    [ -z "$line" ] && continue
    case "$line" in \#*) continue ;; esac
    wait=3
    case "$line" in
        @*) wait=${line%% *}; wait=${wait#@}; line=${line#* } ;;
    esac
    type_line "$line"
    sleep "$wait"
done < "$CMDS"

if [ -n "$BOOT" ]; then
    type_line "exit"
    sleep 2
fi
type_line "exit"
sleep 4

echo "--- 录制会话最后 5 行 ---"
tmux capture-pane -t "$SESSION" -p | tail -5
tmux kill-session -t "$SESSION" 2>/dev/null

if [ -s "$CAST" ]; then
    echo "CAST-OK $CAST ($(wc -c <"$CAST") bytes)"
else
    echo "ERROR: cast empty or missing: $CAST" >&2
    exit 2
fi
