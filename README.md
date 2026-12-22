# 每日流水账本 · Flutter Android App

面向手机场景的记账应用：**微信/支付宝支付通知自动记账 + 官方账单 CSV 导入 + 每日定时提醒**，自动按日建账、月度总消费统计、收入/支出/余额实时统计、本地优先 + 每日实时同步。

## 一、技术栈与约束
- **平台**：Android（Flutter 3.x / Dart 3，Material 3）
- **状态**：Provider；**本地库**：SQLite(sqflite)；**网络**：http；**图表**：fl_chart
- **移动端适配**：锁定竖屏、单手底部抽屉记账、自定义数字键盘（避免系统键盘遮挡）、触控热区 ≥ 48dp、SafeArea 避让刘海/手势条、离线可用、下拉刷新、左滑删除、触感反馈
- **新增依赖**：`file_picker`（选账单文件）、`charset_converter`（GBK 解码）、`flutter_local_notifications` + `timezone`（每日定时提醒）

## 二、功能结构
| 模块 | 能力 |
|---|---|
| 今日账本 | 当日收入/支出/截止当日余额、**本月总消费**、日期左右切换、当日明细、下拉实时同步 |
| 明细 | 按日期范围/类型/渠道/关键词筛选、收入支出合计、**快捷导入账单**、左滑删除、点击编辑 |
| 统计 | **本月总消费醒目卡（含日均/消费天数）**、月度收支趋势柱状图、支出分类占比、每日汇总列表 |
| 我的 | 每日自动记账开关与授权、**微信/支付宝账单 CSV 导入**、**每日定时提醒（自定义时间）**、云端同步状态、服务器地址、登录/注册、期初余额、CSV 导出分享 |
| 悬浮「＋」 | 底部抽屉记账，类型切换、金额键盘、日期、渠道、分类标签、备注 |

## 三、核心操作流程
1. 首次打开 → 在「我的」点「开启通知使用权」→ 在系统设置中允许本 App 读取通知 → 打开「自动记录支付通知」。
2. 之后微信/支付宝弹出「支付成功 ¥XX」通知 → Android `AutoRecordService` 在本机解析金额、收支、商户、平台 → 写入本地队列 → App 回到前台或点「立即读取」时去重入库，明细中标记「自动」。
3. 手工补记：点底部「记一笔」→ 底部抽屉 → 选收支 → 数字键盘输入金额 → 选分类/渠道/日期 → 完成。
4. 数据先写入本地 SQLite，立即重算余额并刷新页面；若已登录，后台增量同步到云端。
5. 明细左滑删除，点击任意条目编辑（自动记录也可修改分类/金额或删除）。
6. 换设备/多端：在「我的」填写服务器地址并登录，自动拉取云端流水。

### 自动记账原理与局限（重要）
- **实现**：Android `NotificationListenerService` 监听微信（`com.tencent.mm`）、支付宝（`com.eg.android.AlipayGphone`）通知，正则提取金额、按关键词判断收支、提取商户，写入本机待导入队列；`notify_key`（通知唯一标识 MD5）+ 数据库唯一索引保证不重复记账。
- **隐私**：**通知原文仅在本机内存中解析，不上传、不落盘存储原文**；写入队列和数据库的只有结构化金额/收支/商户/平台。云端同步为可选且需用户自配服务器，仅同步结构化流水。
- **局限（受平台约束，无法规避）**：
  - 微信/支付宝不开放第三方自动读取账户流水接口，本方案基于系统通知，只能捕捉「有支付通知」的交易；
  - 无通知的交易、关闭了支付通知、被系统折叠/免打扰拦截、或不含金额的通知会漏记，需手工补记；
  - 通知里的商户名可能不完整，分类默认「其他」，可在明细里调整；
  - 部分国产 ROM 会限制通知监听服务后台运行，需将 App 加入自启动/后台白名单；
  - 收款/退款等按关键词推断收支，偶有偏差，请核对「自动」标记的流水。

### 定时提醒与账单导入
- **每日定时提醒**：「我的 → 每日记账提醒」开启并设定时间（默认 21:00），用 `flutter_local_notifications` 注册本地重复通知，到点提醒核对当日花销；重启后静默重调度，不联网。
- **账单 CSV 导入**：「我的 → 导入微信/支付宝账单」或「明细页右上导入图标」选择官方导出的 CSV。自动识别表头、UTF-8/GBK 编码，解析交易时间/金额/收/支/商户/状态/单号，按 `notify_key`（平台+交易单号+金额）去重入库，补齐通知监听漏记的交易。全程本机解析，不上传。
- **月度总消费**：今日页「本月总消费」卡与统计页「本月总消费」醒目卡展示所选月份支出总额、消费天数与日均，可左右切换月份回看历史。
- **每日实时同步**：启动时、App 回到前台、每 15 秒轮询，以及每次新增/修改/删除/自动记账/导入后，均即时拉取本机通知事件并（已登录时）增量同步云端；无网时本地照常记账，联网后自动补传。

## 四、数据字段
### 表 `entries`（流水，金额单位为整数「分」）
| 字段 | 类型 | 说明 |
|---|---|---|
| id | TEXT PK | 客户端生成唯一 ID |
| date | TEXT | 归属业务日期 yyyy-MM-dd |
| type | TEXT | income / expense |
| cents | INTEGER | 正整数金额（分） |
| category | TEXT | 分类 |
| channel | TEXT | 现金/支付宝/微信/银行卡/其他 |
| note | TEXT | 备注 |
| created_at | INTEGER | 创建时间戳(ms) |
| updated_at | INTEGER | 更新时间戳(ms)，用于多端冲突判定 |
| deleted | INTEGER | 软删除标记，同步删除 |
| dirty | INTEGER | 本地待同步标记 |
| source | TEXT | manual / auto（自动通知记账） |
| notify_key | TEXT | 通知去重键（唯一索引），防止同一通知重复入账 |

### 表 `days`（自动创建的每日账本）：`date` PK, `created_at`
### 表 `settings`（键值配置）：`key` PK, `value`（如 opening_balance 期初余额）

## 五、核心逻辑
- **余额结转**：`_entries` 按「日期、创建时间、id」稳定升序，从期初余额逐笔加减，得到每笔 `balanceById` 与每日 `DailySummary(balance)`；金额全程整数分，无浮点误差。
- **自动建账**：`ensureToday()` 幂等创建当天及已有流水涉及的所有日期账本。
- **本地优先同步**：`SyncManager.sync()` = 推送 `dirty=1` 变更 → 拉取 `since` 之后的远端变更 → 按 `updated_at` 采用 Last-Write-Wins 合并 → 清除已同步 dirty → 保存同步游标。无网时保留 dirty，联网/下拉刷新自动重试。

## 六、云端同步协议（可对接任意后端）
客户端在「我的」填写 `baseUrl`（如 `https://api.example.com/v1`），登录后携带 `Authorization: Bearer <token>`。

| 方法 | 路径 | 请求 | 响应 |
|---|---|---|---|
| POST | `/auth/register` | `{account, password}` | `{token}` |
| POST | `/auth/login` | `{account, password}` | `{token}` |
| POST | `/auth/logout` | `{}` | `{}` |
| POST | `/entries/sync` | `{since: <ms>, changes: [Entry...]}` | `{server_time: <ms>, changes: [Entry...]}` |

`Entry` 字段同表 `entries`（驼峰或下划线均可，后端需一致）。服务端按 `updated_at` 存储最新记录并返回 `updated_at > since` 的全部变更（含 `deleted=1` 的墓碑）。

**最小 Node/Express 示例**（仅示意，生产需加密码哈希、HTTPS、按用户隔离）：

```js
const express = require('express');
const app = express();
app.use(express.json());
const users = {}, entries = new Map(); // 生产请替换为数据库

app.post('/auth/register', (req, res) => {
  const { account, password } = req.body;
  if (users[account]) return res.status(409).json({ message: '账号已存在' });
  users[account] = { password, token: 'tok-' + account };
  res.json({ token: users[account].token });
});
app.post('/auth/login', (req, res) => {
  const u = users[req.body.account];
  if (!u || u.password !== req.body.password)
    return res.status(401).json({ message: '账号或密码错误' });
  res.json({ token: u.token });
});
app.post('/entries/sync', (req, res) => {
  const { since = 0, changes = [] } = req.body;
  for (const e of changes) {
    const prev = entries.get(e.id);
    if (!prev || e.updated_at >= prev.updated_at) entries.set(e.id, e);
  }
  const remote = [...entries.values()].filter(e => e.updated_at > since);
  res.json({ server_time: Date.now(), changes: remote });
});
app.listen(3000);
```

也可对接 Supabase：用 Edge Function 实现 `/entries/sync`，表结构与 `entries` 一致，用 RLS 按 `auth.uid()` 隔离用户数据。

> **已提供可直接运行的云端后端**：同级目录 `cloud_server/`（零第三方依赖 Node.js），实现了上述全部协议，含账户隔离、scrypt 密码哈希、token、LWW 冲突处理与单调游标增量同步，已通过 18 项自动化测试 + 双设备同步闭环验证。部署见 `cloud_server/README.md`。App「我的 → 服务器地址」填后端地址即可真同步。

## 七、构建与运行
需已安装 Flutter SDK（3.x）、Android SDK 与 JDK 17。

```bash
cd daily_ledger_app
flutter create . --platforms=android   # 首次执行：补齐/对齐本Flutter版本的Android图标与Gradle模板
flutter pub get
flutter run                            # 连接 Android 手机或模拟器调试
flutter build apk --release            # 生成 release APK：build/app/outputs/flutter-apk/app-release.apk
```

> 说明：`flutter create . --platforms=android` 会用当前 Flutter 版本的官方模板补齐 `android/` 下的启动图标等二进制资源并对齐 Gradle 版本，不会删除 `lib/` 源码，也不会丢失 `pubspec.yaml` 中已声明的依赖。生成的 APK 可直接安装到 Android 手机。

## 八、说明
- **不连接微信/支付宝自动扣款或账单**：平台不开放个人第三方实时流水接口；本 App 专注手工记账与多端同步。
- **云端可选**：不填写服务器地址时，App 以纯本地模式完整运行；填写并登录后启用多端同步。
- **自动记账需授权**：第一次使用需在系统设置中开启「通知使用权」，且仅在本机解析通知，不上传任何通知内容。
- 本机若无 Flutter SDK，需在有 Flutter 环境的机器上执行构建命令。
