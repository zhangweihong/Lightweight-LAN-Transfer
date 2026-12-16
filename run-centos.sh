#!/usr/bin/env bash

set -u

# 定位到项目根目录，确保从任意路径执行都能找到 server.js。
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="filetransporter"
PID_FILE="$SCRIPT_DIR/${APP_NAME}.pid"
LOG_DIR="$SCRIPT_DIR/logs"
LOG_FILE="$LOG_DIR/${APP_NAME}.log"

# 允许在启动前通过环境变量覆盖端口、监听地址和数据目录。
PORT="${PORT:-3780}"
HOST="${HOST:-0.0.0.0}"
DATA_DIR="${DATA_DIR:-$SCRIPT_DIR/data}"

mkdir -p "$LOG_DIR" "$DATA_DIR"

is_running() {
  if [[ ! -f "$PID_FILE" ]]; then
    return 1
  fi

  local pid
  pid="$(cat "$PID_FILE" 2>/dev/null)"
  if [[ -z "$pid" ]]; then
    return 1
  fi

  if kill -0 "$pid" 2>/dev/null; then
    return 0
  fi

  rm -f "$PID_FILE"
  return 1
}

start_app() {
  if is_running; then
    echo "$APP_NAME 已在后台运行，PID: $(cat "$PID_FILE")"
    return 0
  fi

  if ! command -v node >/dev/null 2>&1; then
    echo "未检测到 node，请先安装 Node.js 18+。"
    return 1
  fi

  echo "启动 $APP_NAME ..."
  nohup env PORT="$PORT" HOST="$HOST" DATA_DIR="$DATA_DIR" \
    node "$SCRIPT_DIR/server.js" >>"$LOG_FILE" 2>&1 &
  local pid=$!
  echo "$pid" >"$PID_FILE"
  sleep 1

  if kill -0 "$pid" 2>/dev/null; then
    echo "$APP_NAME 启动成功"
    echo "PID: $pid"
    echo "日志: $LOG_FILE"
    echo "访问地址: http://127.0.0.1:$PORT"
    return 0
  fi

  echo "$APP_NAME 启动失败，请查看日志: $LOG_FILE"
  rm -f "$PID_FILE"
  return 1
}

stop_app() {
  if ! is_running; then
    echo "$APP_NAME 当前未运行"
    return 0
  fi

  local pid
  pid="$(cat "$PID_FILE")"
  echo "停止 $APP_NAME，PID: $pid"
  kill "$pid" 2>/dev/null || true

  for _ in {1..10}; do
    if ! kill -0 "$pid" 2>/dev/null; then
      rm -f "$PID_FILE"
      echo "$APP_NAME 已停止"
      return 0
    fi
    sleep 1
  done

  echo "进程未在预期时间内退出，尝试强制停止"
  kill -9 "$pid" 2>/dev/null || true
  rm -f "$PID_FILE"
  echo "$APP_NAME 已强制停止"
}

status_app() {
  if is_running; then
    echo "$APP_NAME 正在运行，PID: $(cat "$PID_FILE")"
    echo "日志: $LOG_FILE"
  else
    echo "$APP_NAME 当前未运行"
  fi
}

show_logs() {
  mkdir -p "$LOG_DIR"
  touch "$LOG_FILE"
  tail -f "$LOG_FILE"
}

case "${1:-start}" in
  start)
    start_app
    ;;
  stop)
    stop_app
    ;;
  restart)
    stop_app
    start_app
    ;;
  status)
    status_app
    ;;
  logs)
    show_logs
    ;;
  *)
    echo "用法: $0 {start|stop|restart|status|logs}"
    exit 1
    ;;
esac
