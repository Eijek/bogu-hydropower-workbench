# 水电站智能维护工作台

开发范围与版本日志见 [开发者手册](开发者手册.md)。首版是本地课题演示。接手续读「先读我.md」和「交接资料/当前进度与工作流.md」。

## macOS 应用

在 Apple 芯片且运行 macOS 26 或更新版本的 Mac 上，双击「应用」目录里的「水电站智能维护工作台.app」。应用会自动启动内置数据服务，使用 Application Support 下的独立演示库。侧栏覆盖设备总览、巡检上报、缺陷与维修、设备履历、现场巡检和维修复测。

重新构建时，先在 `backend/` 执行 `uv sync --locked`，再从项目根目录运行 `bash macos/scripts/build-app.sh`。构建需要 Xcode 对应的 macOS 26 或更新 SDK。脚本生成本机签名的应用和 ZIP。若已用单独的 Python 运行时和依赖安装目录，可用 `HWM_PYTHON` 和 `HWM_SITE_PACKAGES` 指定位置。

首次启动可用 `HWM_IMPORT_DB` 指定旧版 SQLite 文件。自检可执行：

```sh
"./应用/水电站智能维护工作台.app/Contents/MacOS/MaintenanceWorkbench" --self-test
```

## 网页版本环境

- Node.js 24.12 或更新的 24.x 与 npm
- Python 3.12 和 uv

网页维护使用本机可调用的 Node.js 24.x 与 npm。运行前可通过 `node -v` 和 `npm -v` 核对环境。

## 网页版本启动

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
