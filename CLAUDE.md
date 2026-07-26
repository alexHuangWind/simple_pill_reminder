# Simple Pill Reminder — 项目约定

离线、无账号、无订阅的吃药提醒 App。完整背景见 `README.md`,产品决策见 `../app-opportunity-research/`。
（本文件给所有子智能体提供项目上下文;通用的角色定义在全局 `~/.claude/agents/`。）

## 技术栈
- Flutter / Dart，minSdk 26 / iOS 14+
- Drift（本地 DB）+ Riverpod（状态）+ flutter_local_notifications + timezone

## 架构红线（改任何代码都要守住）
- **Drift 数据库是唯一真相源**：所有通知都从 `db.activeMedications()` 派生。改了药品数据后必须经 `AppSync.resync(db)` 重排通知，不要在别处手搓调度。
- 通知调度全部集中在 `lib/notification_service.dart`；状态用 Riverpod provider 暴露（`lib/data/providers.dart`）。
- 保持离线 / 无账号 / 无订阅：不引入需要联网、账号或后端的依赖。
- 重复规则只有「每天 / 指定星期」，都用系统重复型（每条占 1 名额）避开 iOS 64 条上限；`syncSchedules` 全局封顶 60 条，超出在 EventLog 记 `TRUNCATED`。
- 已移除「贪睡 Later」和「每 X 天」：`DoseStatus.later` / `ReminderType` 的索引仍受历史数据约束，删枚举值需配 `beforeOpen` 迁移（见 database.dart）。通知动作只有 Taken / Skip。

## 产品红线
- 本 App 只是「提醒 + 记录本」：**不做医疗建议、剂量指导、药物相互作用**。任何功能不能越过这条线。
- 目标人群偏大龄 / 慢病：简单、可靠、不打扰、不羞辱（漏服状态要体面）。
- 可靠性 > 功能数量：一个「到点一定响」的提醒，价值高于花哨功能。

## 代码地图
- `lib/notification_service.dart` — 全部通知调度（daily / weekly / 权限 / pending）
- `lib/data/` — Drift DB、Riverpod providers、schedule 时间计算、被杀期间动作的 pending 队列
- `lib/ui/` — Today / Medications / Add-Edit / History / Settings 页面
- `lib/app_sync.dart` — 启动/恢复时回灌被杀期间捕获的动作 + 重排通知

## 测试约定
- `flutter analyze` 必须零问题；纯逻辑改动跑 `flutter test`。
- 真机可靠性测试（被杀 / 重启 / Doze / 时区 / 64 条上限）由开发者本人手测，见 `TEST_CASES.md` / `RELIABILITY_TEST_PLAN.md`。**不要自动跑 `flutter run` 或 adb**——产出手测 checklist 即可。
- 开发测试台（Settings → Reliability test harness）已用 `kDebugMode` 关在 release 之外。
