# JustHighlights GitHub Actions CI 与版本发布 Workflow 设计规格

- **日期**：2027-01-01
- **状态**：设计已确认，待用户审阅规格文档
- **目标范围**：
  1. 新增 `main` 分支 CI workflow（`.github/workflows/ci.yml`）：在本地直接 `push` 到 `main`、PR 合并到 `main`（同样触发 `push`）以及 `pull_request` 指向 `main`（合并前门禁）时自动运行完整测试与 Release `.app` 打包验证；
  2. 新增独立、可在本地复跑与自动化测试的发布打包脚本（`scripts/package-release.sh`）：校验版本 tag 与 `AppSupport/Info.plist` 一致性，构建 Apple Silicon（`arm64`）Ad-hoc 签名 `.app`，打包标准简洁版 `.dmg`（含 `Applications` 快捷方式）、`.zip` 与 `SHA256SUMS.txt` 并执行完整性自检；
  3. 新增版本发布 workflow（`.github/workflows/release.yml`）：推送 SemVer 版本 tag（`v*.*.*`）后，校验版本号与全量测试通过，构建打包并创建 **Draft（草稿）** GitHub Release 且上传全部发布文件，支持预发布自动标记与安全可重试的草稿更新。

---

## 1. 背景与目标

### 1.1 现状

- 仓库为原生 macOS 14.0+ Swift Package（`Package.swift`，`swift-tools-version: 5.10`），包含 6 个测试 target（`AppLocalizationTests`、`CoreModelTests`、`StorageTests`、`CaptureEngineTests`、`CaptureCoordinatorTests`、`JustHighlightsUITests`）。
- 现有打包脚本 [scripts/bundle-app.sh](file:///Users/czen/Workspace/MyProject/JustHighlights/scripts/bundle-app.sh) 支持 `BUILD_CONFIG=release` 与 `CODESIGN_IDENTITY`（默认 `-` Ad-hoc 签名），产出 `build/JustHighlights.app` 并内置 `LC_BUILD_VERSION`、多语言 `.lproj`、内置字体与图标完整性检查。
- 仓库尚无 `.github/workflows/` 目录，也没有 `.dmg` / `.zip` / `SHA256SUMS.txt` 的自动化打包与 GitHub Release 发布流程。
- [Package.swift](file:///Users/czen/Workspace/MyProject/JustHighlights/Package.swift#L7-L19) 中存在针对仅安装 Command Line Tools 环境的 `useCLTTestingPluginFallback` 探测逻辑：当 `DEVELOPER_DIR` 和 `SDKROOT` 均未设置且 `/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing` 存在时，会追加 CLT 的 `-plugin-path`。在 GitHub Actions `macos-15` runner 上必须显式导出 `DEVELOPER_DIR="$(xcode-select -p)"`（指向 `Xcode*.app`），避免误触发 CLT 回退。

### 1.2 核心目标

1. **主干质量门禁（CI）**：任何面向 `main` 的 PR 合并前、PR 合并后以及直接推送到 `main` 的变更，均在 GitHub Actions macOS 环境中自动通过 `swift test` 与 Release `.app` 打包校验。
2. **可重复、可本地验证的发布打包**：将版本校验、`.app` 构建、`.dmg` / `.zip` 封装与 SHA256 校验收口到独立的 `scripts/package-release.sh`，在本地即可通过自动化测试验证逻辑，消除 YAML 内联大段 bash 的脆性。
3. **安全可控的 Tag 发布（Release）**：推送符合 `v*.*.*` 规范的 tag 时自动跑完校验、测试与打包，以 **Draft** 状态创建 GitHub Release 并上传产物，供维护者人工检查 Release Notes 与附件后再点击发布；绝不静默覆盖已发布的同名 Release。

---

## 2. 非目标（YAGNI 边界）

- 不接入付费 Apple Developer ID 代码签名与 Apple Notary Service 公证（当前使用免费开源分发的 Ad-hoc 签名 `CODESIGN_IDENTITY="-"`，并在 Release Notes 中附带 `xattr -cr /Applications/JustHighlights.app` 运行说明；架构预留 `CODESIGN_IDENTITY` 环境变量以便未来平滑扩展）。
- 不构建 Intel（`x86_64`）或 Universal 通用二进制，本次仅发布 Apple Silicon（`arm64`）单架构产物。
- 不制作依赖 Finder AppleScript 或自定义背景图的精美排版 `.dmg`，采用零 GUI 依赖、headless CI 100% 稳定的标准简洁版 `.dmg`（内含 `JustHighlights.app` 与 `Applications` 快捷方式）。
- 不抽离 `.github/actions/` 共享 Composite Action（仅 2 个精简 workflow，保持每个 workflow 文件自包含、从上到下直观可读）。
- 不修改现有业务 Swift 源码或 `Package.swift`。

---

## 3. 总体架构与文件边界

采用 **方案 A（精简 Workflow YAML + 独立本地可测打包脚本）**：

```text
.github/
  workflows/
    ci.yml                  # main 分支 CI：push + pull_request -> swift test + Release bundle 校验
    release.yml             # tag 发布：v*.*.* -> 版本校验 + swift test + 打包 + Draft GitHub Release 上传
scripts/
  bundle-app.sh             # （已有）编译、组装 JustHighlights.app、校验资源与签名
  package-release.sh        # （新增）tag/Info.plist 版本校验 + 调 bundle-app.sh + 生成 .dmg/.zip/SHA256SUMS.txt
  test-release-workflow.sh  # （新增）本地自动化测试脚本：覆盖 package-release.sh 行为与两个 workflow YAML 契约校验
```

数据流：

```text
[PR / push to main]
  └─ ci.yml
       ├─ export DEVELOPER_DIR="$(xcode-select -p)"
       ├─ restore .build cache
       ├─ swift test
       ├─ BUILD_CONFIG=release CODESIGN_IDENTITY="-" ./scripts/bundle-app.sh
       └─ codesign --verify --deep --strict build/JustHighlights.app

[push tag vX.Y.Z / vX.Y.Z-prerelease]
  └─ release.yml
       ├─ ./scripts/package-release.sh --tag "$GITHUB_REF_NAME" --verify-tag-only  (fail-fast)
       ├─ export DEVELOPER_DIR="$(xcode-select -p)"
       ├─ restore .build cache
       ├─ swift test
       ├─ ./scripts/package-release.sh --tag "$GITHUB_REF_NAME" --output-dir build/release
       │    ├─ 再次校验 tag 与 AppSupport/Info.plist 版本一致
       │    ├─ BUILD_CONFIG=release CODESIGN_IDENTITY="-" ./scripts/bundle-app.sh
       │    ├─ codesign --verify --deep --strict & lipo -archs 检查含 arm64
       │    ├─ ditto -> JustHighlights-<tag>-macos-arm64.zip
       │    ├─ hdiutil create + verify -> JustHighlights-<tag>-macos-arm64.dmg
       │    └─ shasum -a 256 + 回验 -> SHA256SUMS.txt
       └─ gh release create --draft [--prerelease] --notes-file ... --generate-notes <3 assets>
            (若同 tag 已存在 Draft 则 gh release upload --clobber 更新附件；若已正式发布则报错中止)
```

---

## 4. 详细设计

### 4.1 `main` 分支 CI Workflow（`.github/workflows/ci.yml`）

- **Workflow 名称**：`CI`
- **触发器（`on`）**：
  ```yaml
  on:
    push:
      branches: [main]
    pull_request:
      branches: [main]
    workflow_dispatch:
  ```
  说明：GitHub 上 PR 合并到 `main` 会触发 `push`（`branches: [main]`），而 PR 打开/更新/重开会触发 `pull_request`（`branches: [main]`）。这样既在合并前拦住坏代码，又在本地直接 push 或 PR 合并后对 `main` 主干执行最终验证，且不会因同一合并事件重复触发两次。
- **最小权限**：
  ```yaml
  permissions:
    contents: read
  ```
- **并发控制**：
  ```yaml
  concurrency:
    group: ci-${{ github.workflow }}-${{ github.ref }}
    cancel-in-progress: ${{ github.event_name == 'pull_request' }}
  ```
  说明：同一 PR 连续追加提交时自动取消过时的旧运行；对 `main` 的 `push` 运行永不取消，保证每次主干状态都被完整验证。
- **Job 配置（`test-and-bundle`）**：
  - `runs-on: macos-15`（Apple Silicon `arm64`，预装 Xcode）
  - `timeout-minutes: 30`
- **执行步骤**：
  1. `actions/checkout@v4`
  2. **配置 Xcode 工具链并生成工具链指纹**（step id: `toolchain`）：
     - 计算 `DEVELOPER_DIR="$(xcode-select -p)"` 并写入 `$GITHUB_ENV`
     - 打印 `xcodebuild -version` 与 `swift --version`
     - 将 `xcodebuild -version` 与 `swift --version` 的输出做 SHA256 截断（前 12 位）作为 `fingerprint` 写入 `$GITHUB_OUTPUT`（无空格、任意 Xcode/Swift 升级自动失效旧缓存）
  3. **缓存 SwiftPM 构建目录**（`actions/cache@v4`）：
     - `path: .build`
     - `key: ${{ runner.os }}-${{ runner.arch }}-toolchain-${{ steps.toolchain.outputs.fingerprint }}-${{ hashFiles('Package.resolved') }}`
     - `restore-keys: ${{ runner.os }}-${{ runner.arch }}-toolchain-${{ steps.toolchain.outputs.fingerprint }}-`
  4. **运行全量测试**：`swift test`
  5. **构建并校验 Release `.app` 包**：
     ```bash
     BUILD_CONFIG=release CODESIGN_IDENTITY="-" ./scripts/bundle-app.sh
     codesign --verify --deep --strict build/JustHighlights.app
     ```

### 4.2 发布打包脚本（`scripts/package-release.sh`）

- **基本约束**：`#!/usr/bin/env bash`、`set -euo pipefail`，定位仓库根目录后执行，不依赖外部 Homebrew 工具（仅使用 macOS 原生 `plutil`、`codesign`、`lipo`、`ditto`、`hdiutil`、`shasum`）。
- **命令行参数**：
  | 参数 | 必填 | 默认值 | 行为说明 |
  | --- | --- | --- | --- |
  | `--tag <tag>` | 是 | 无 | 发布版本 tag，如 `v1.21.1` 或 `v1.22.0-beta.1` |
  | `--output-dir <dir>` | 否 | `build/release` | 产物输出目录（运行打包前清空目标目录中的旧产物或重建目录） |
  | `--verify-tag-only` | 否 | 关闭 | 仅校验 tag 语法与 `AppSupport/Info.plist` 版本匹配后返回 `0` |
  | `--skip-build` | 否 | 关闭 | 跳过调用 `scripts/bundle-app.sh`，直接使用现有 `build/JustHighlights.app` 进行签名/架构校验与封装 |
  | `--info-plist <path>` | 否 | `AppSupport/Info.plist` | 指定 `Info.plist` 路径（便于单元测试隔离临时 plist） |
  | `--app-bundle <path>` | 否 | `build/JustHighlights.app` | 指定 `.app` 路径（与 `--skip-build` 配合便于自动化测试） |
  任何未知参数或缺失 `--tag` 时输出用法到 stderr 并以非零退出。
- **版本校验规则**：
  - 使用正则 `^v([0-9]+\.[0-9]+\.[0-9]+)(-[0-9A-Za-z.-]+)?$` 校验 `--tag`。
  - 提取主版本号 `TAG_BASE_VERSION="${BASH_REMATCH[1]}"`（例如 `v1.21.1` -> `1.21.1`，`v1.22.0-beta.1` -> `1.22.0`）。
  - 使用 `plutil -extract CFBundleShortVersionString raw "${INFO_PLIST}"` 读取应用版本号 `PLIST_VERSION`。
  - 若 `TAG_BASE_VERSION != PLIST_VERSION`，向 stderr 输出明确错误信息（包含 tag、期望主版本与 `Info.plist` 当前版本）并退出 `1`。
  - 若传入 `--verify-tag-only`，校验通过后打印确认日志并退出 `0`。
- **构建与二进制校验**：
  - 当未指定 `--skip-build` 时，调用：
    ```bash
    BUILD_CONFIG=release CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}" "${ROOT_DIR}/scripts/bundle-app.sh"
    ```
  - 校验 `${APP_BUNDLE}` 存在且为目录。
  - 执行 `codesign --verify --deep --strict "${APP_BUNDLE}"`。
  - 读取可执行文件 `${APP_BUNDLE}/Contents/MacOS/JustHighlightsApp` 的架构列表 `lipo -archs`，校验包含 `arm64`（若不包含则报错退出，防止产物名与架构不符）。
- **产物封装与校验**：
  - 产物文件名固定格式：
    - `DMG_NAME="JustHighlights-${TAG}-macos-arm64.dmg"`
    - `ZIP_NAME="JustHighlights-${TAG}-macos-arm64.zip"`
    - `CHECKSUM_NAME="SHA256SUMS.txt"`
  - 输出目录初始化：创建 `${OUTPUT_DIR}`，删除同名旧产物后生成新文件。
  - **`.zip` 封装**：
    ```bash
    ditto -c -k --sequesterRsrc --keepParent "${APP_BUNDLE}" "${OUTPUT_DIR}/${ZIP_NAME}"
    ```
  - **标准简洁版 `.dmg` 封装**：
    - `STAGING_DIR="$(mktemp -d)"` 并注册 `trap 'rm -rf "${STAGING_DIR}"' EXIT` 确保无论成功或失败均清理临时目录。
    - `ditto "${APP_BUNDLE}" "${STAGING_DIR}/JustHighlights.app"`
    - `ln -s /Applications "${STAGING_DIR}/Applications"`
    - 生成只读压缩镜像：
      ```bash
      hdiutil create \
        -volname "JustHighlights ${TAG}" \
        -srcfolder "${STAGING_DIR}" \
        -ov \
        -format UDZO \
        "${OUTPUT_DIR}/${DMG_NAME}"
      ```
    - 校验镜像完整性：`hdiutil verify "${OUTPUT_DIR}/${DMG_NAME}"`
  - **校验和生成与回验**：
    ```bash
    (
      cd "${OUTPUT_DIR}"
      shasum -a 256 "${DMG_NAME}" "${ZIP_NAME}" > "${CHECKSUM_NAME}"
      shasum -a 256 -c "${CHECKSUM_NAME}"
    )
    ```

### 4.3 版本发布 Workflow（`.github/workflows/release.yml`）

- **Workflow 名称**：`Release`
- **触发器（`on`）**：
  ```yaml
  on:
    push:
      tags:
        - 'v[0-9]*.[0-9]*.[0-9]*'
  ```
  说明：仅匹配类似 `v1.21.1`、`v1.22.0-beta.1` 的版本 tag，忽略任意非版本 tag；严格 SemVer 格式由 `scripts/package-release.sh --verify-tag-only` 兜底校验。
- **最小权限**：
  ```yaml
  permissions:
    contents: write
  ```
- **并发控制**：
  ```yaml
  concurrency:
    group: release-${{ github.ref }}
    cancel-in-progress: false
  ```
- **Job 配置（`release`）**：
  - `runs-on: macos-15`
  - `timeout-minutes: 40`
- **执行步骤**：
  1. `actions/checkout@v4`（`fetch-depth: 0`）
  2. **Fail-fast 版本校验**：
     ```bash
     ./scripts/package-release.sh --tag "${GITHUB_REF_NAME}" --verify-tag-only
     ```
  3. **配置 Xcode 工具链并生成工具链指纹**（与 `ci.yml` 一致，导出 `DEVELOPER_DIR` 并输出 `fingerprint`）
  4. **缓存 SwiftPM 构建目录**（`actions/cache@v4`，与 `ci.yml` 一致）
  5. **发布前全量测试**：`swift test`
  6. **构建与封装 Release 产物**：
     ```bash
     ./scripts/package-release.sh --tag "${GITHUB_REF_NAME}" --output-dir build/release
     ```
  7. **生成 Release Notes 头部文件并创建/更新 Draft Release**（使用 runner 预装的官方 `gh` CLI，注入 `GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}`）：
     - 生成临时 Markdown 文件（例如 `build/release/release-notes-header.md`），包含：
       - 系统要求：macOS 14.0+ / Apple Silicon (`arm64`)
       - 安装方式：打开 `.dmg` 将 `JustHighlights.app` 拖入 `Applications`（或解压 `.zip`）
       - Gatekeeper 首次运行说明：`xattr -cr /Applications/JustHighlights.app`
       - 完整性校验命令：`shasum -a 256 -c SHA256SUMS.txt`
     - 预发布标记判定：若 `[[ "${TAG}" == *-* ]]`，则附加 `--prerelease`。
     - 幂等与防覆盖逻辑：
       - 先执行 `gh release view "${TAG}" --json isDraft --jq '.isDraft'` 并捕获 stdout/stderr/exit code：
         - **退出码为 `0` 且输出 `false`**：该 tag 已存在**正式发布**的 Release → 打印错误并退出 `1`，严禁覆盖已发布版本。
         - **退出码为 `0` 且输出 `true`**：该 tag 已存在**Draft 草稿** Release（例如上次失败后重跑）→ 执行 `gh release upload "${TAG}" --clobber "${DMG_PATH}" "${ZIP_PATH}" "${CHECKSUMS_PATH}"` 安全更新附件。
         - **退出码非 `0` 且 stderr（不区分大小写）包含 `release not found`**：尚无该 tag 的 Release → 使用完整命令数组 `GH_ARGS`（兼容 macOS 默认 Bash 3.2 的 `set -u`，避免空数组展开报错）执行：
           ```bash
           GH_ARGS=(
             release create "${TAG}"
             "${DMG_PATH}"
             "${ZIP_PATH}"
             "${CHECKSUMS_PATH}"
             --draft
             --title "${TAG}"
             --notes-file "${NOTES_FILE}"
             --generate-notes
           )
           if [[ "${TAG}" == *-* ]]; then
             GH_ARGS+=(--prerelease)
           fi
           gh "${GH_ARGS[@]}"
           ```
         - **其他错误（网络/鉴权异常）**：原样打印 stderr 并退出 `1`。

---

## 5. 异常处理与边界情况

| 场景 | 预期行为 |
| --- | --- |
| 推送非版本 tag（如 `experiment`） | 不触发 `release.yml` |
| 推送畸形版本 tag（如 `v1.2.3_bad`） | `package-release.sh --verify-tag-only` 立即失败，不跑测试也不创建 Release |
| Tag 版本号与 `AppSupport/Info.plist` 不一致 | `package-release.sh --verify-tag-only` 立即失败并提示需同步 `CFBundleShortVersionString` |
| 任意测试失败 | CI / Release 在 `swift test` 阶段失败中止，不打包也不创建 Release |
| 缺少字体/多语言/图标资源或 `LC_BUILD_VERSION` 异常 | `scripts/bundle-app.sh` 校验失败中止 |
| 代码签名损坏或非 `arm64` 二进制 | `codesign --verify` 或 `lipo -archs` 失败中止 |
| DMG 镜像损坏或校验和不匹配 | `hdiutil verify` 或 `shasum -a 256 -c` 失败中止 |
| 重跑失败的 Draft Release 任务 | 识别已有 Draft Release 并通过 `gh release upload --clobber` 幂等覆盖草稿附件 |
| 对已正式发布的 tag 误重跑 Release | 检测到 `isDraft == false` 后立即报错退出，保护线上发布文件 |
| 同一 PR 连续 push 多个 commit | `ci.yml` 自动取消旧 PR 任务，仅保留最新提交的检查；`main` 分支 `push` 任务不被取消 |

---

## 6. 验证与测试策略

所有实现将在独立隔离 worktree（`.worktrees/github-workflows`，分支 `feat/github-workflows`）内按 TDD 与项目双独立 Subagent 流程完成：

1. **脚本语法与自动化单元测试（`scripts/test-release-workflow.sh`）**：
   - `bash -n scripts/package-release.sh` 语法检查；
   - 测试合法正式 tag（匹配 `Info.plist`）与合法预发布 tag（如 `v1.21.1-beta.1`）通过 `--verify-tag-only`；
   - 测试版本号不匹配（如 `v9.9.9`）与非法格式（如 `1.21.1`、`v1.2.3_bad`）均以非零退出并输出清晰错误信息；
   - 使用真实构建好的 `.app` 执行打包测试：校验生成的 `.dmg`、`hdiutil verify`、只读挂载 DMG 后确认内含 `JustHighlights.app` 与指向 `/Applications` 的 `Applications` 软链、解压 `.zip` 后通过 `codesign --verify --deep --strict`、校验 `SHA256SUMS.txt` 仅含文件名且 `shasum -a 256 -c` 通过；
   - 使用系统内置 Ruby `YAML.safe_load` 解析 `.github/workflows/ci.yml` 与 `.github/workflows/release.yml`，断言关键字段（触发器、权限、并发策略、`macos-15`、`DEVELOPER_DIR`、`swift test`、`bundle-app.sh`、`package-release.sh`、`--draft`、`--prerelease`、`--generate-notes`、防覆盖已发布 Release 逻辑）。
2. **完整端到端本地验证**：
   - 运行全套 `swift test`（确保 6 个 target 全部通过）；
   - 运行完整 `./scripts/package-release.sh --tag v1.21.1`（不带 `--skip-build`，完整触发 Release 编译、打包与校验），并清理生成的临时产物。
