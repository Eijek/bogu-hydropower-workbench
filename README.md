# 水电站智能维护工作台

开发范围与版本日志见 [开发者手册](开发者手册.md)。首版是本地课题演示。

## 环境

- Node.js 24.12 或更新的 24.x 与 npm
- Python 3.12 和 uv

本工作区临时安装的 Node.js 位于项目上两级的 `work/toolchain/node-v24.22.3-darwin-arm64/bin`。若系统已配置 Node.js，可用系统版本。

## 本地启动

从项目根目录打开两个终端。在后端终端执行：

```sh
cd backend
uv sync --locked
uv run --locked alembic upgrade head
uv run --locked python -m hwm.seed
uv run --locked uvicorn hwm.main:app --host 127.0.0.1 --port 8000
```

在前端终端执行：

```sh
cd frontend
npm ci
npm run dev
```

打开 Vite 打印的本地地址。后端接口文档位于 `http://127.0.0.1:8000/docs`。

## 演示

初始库有两条正常数据和一条 11:00 的异常。可从设备履历打开已有异常，也可以用独立新库走完整录入路径：

```sh
cd backend
export HWM_DB="$PWD/hwm-recording.db"
uv run --locked alembic upgrade head
uv run --locked python -m hwm.seed --history-only
uv run --locked uvicorn hwm.main:app --host 127.0.0.1 --port 8000
```

在「新建巡检」填 2026-11-24 11:00、3.4 L/min 和轻微渗漏描述。进入缺陷后填处理结果、样例密封件 1 件、14:30 复测为 1.3 L/min 及复测结论。保存、归档，再回到设备履历查看趋势和记录。新版设计评审入口为 [可点击评审稿](design/浅色后台评审/index.html)。

## 验收

先完成本地依赖安装。在 `backend/` 运行 `uv run --locked pytest -q`。然后在 `frontend/` 运行 `npx playwright install chromium --only-shell`，在项目根目录运行 `./scripts/acceptance.sh`。最后用 `npm run build` 生成前端构建产物。
