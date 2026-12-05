# dsh-qqbot 审批按钮回执修复（0.5.5）

针对 `@tencent-connect/dsh-qqbot@0.5.5` 的补丁：修 **C2C 私聊**里点审批卡「✅ 允许一次」后手机弹「请求第三方失败」、按钮不变灰、再点弹「请勿重复操作」的问题。

## 现象

- 点「允许一次」→ 手机 toast「请求第三方失败」，按钮不变成「✓ 已允许」；
- 再点一次 → 「请勿重复操作」；
- 但服务端审批其实已经生效（`approval/decided = allowed-once`），命令照常执行。

## 根因

`lib/gateway/bootstrap.js` 的 interaction handler 是「先派发、后回执」：

```js
const matched = dispatchInteraction(event, manager);
await bot.acknowledgeInteraction(event.id, matched ? 0 : 3);
```

`dispatchInteraction()` 会 settle 审批 → 立刻起审批流水线（spawn pwsh / 沙箱准备），同步占住事件循环约 1.6 s。等它返回再发 `PUT /interactions/{id}`，手机 QQ 的等待窗口（约 1.6–2 s）已经超时。

## 修复

1. **先回执、后派发**：用 `button_data` 顶层 `t`（approval / question）判断是不是本插件的按钮，先 ack 再 settle；
2. **连接预热**：审批卡挂出期间每 2.5 s 打一次轻量 `GET /gateway`（最长 5 分钟），避免点击时冷握手；
3. **回执诊断日志**（可选）：只记录状态码 / 错误类型 / 耗时，可用 `QQBOT_ACK_LOG` 指定路径。

## 验证（作者环境：Windows 11 + 移动网络 + 代理）

| 场景 | ack 耗时 | 手机表现 |
|---|---|---|
| 修复前 | 1825 ms | 「请求第三方失败」 |
| 仅预热 | 1599 ms | 擦边成功 |
| 先回执后派发 + 预热 | **187 ms** | 「操作成功」+ 按钮 ✓ |

## 应用

在插件根目录（`.../node_modules/@tencent-connect/dsh-qqbot`）执行：

```bash
git apply --check fix-approval-ack.patch
git apply fix-approval-ack.patch
```

然后重启 DeepSeek Harness。适用版本：0.5.5（`package.json` 校验）。

## 插件升级后

插件升级/重装会整包覆盖，补丁丢失。用脚本重打：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\reapply-patch.ps1
```

## 许可

- 上游 `@tencent-connect/dsh-qqbot` 为 MIT 许可，版权归 Tencent Connect；
- 本仓库只包含**补丁差异与辅助脚本**，不含上游完整源码，同样以 MIT 提供。

## 已知限制

- 仅在 0.5.5 + `@tencent-connect/qqbot-nodejs` 1.1.0 上验证；
- 回执日志默认路径为作者环境路径，其他环境请设置 `QQBOT_ACK_LOG`；
- 未处理 `action.unsupport_tips` 缺失、`action.click_limit` 已弃用等按钮字段问题。
