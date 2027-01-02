---
title: windows-dist-verify
test_scope: WDV
owns:
  - poc/windows/w1-w7-verify/**
---

## windows-dist-verify

Issue #19 の PoC-W (W1〜W5、W7) を、未パッケージ + HKCU 登録の配布形式で検証するための Dart コード。
実装は、可能な限りすべて、テスト駆動で行う。FFI の呼び出しと実機での確認 (kill、再起動、ログオフ) は手動検証とする。必要な場合は、専用コマンドによる実機テストで確かめる。

## テスト対象の略語

| 略語  | 対象                                                                                                   |
| ----- | ------------------------------------------------------------------------------------------------------ |
| `NID` | `normalizeId`                                                                                          |
| `ATP` | `parseAt`                                                                                              |
| `MDL` | `kGroup` (`models.dart` の共有定数)                                                                    |
| `MAP` | `SqliteStore` の get / all / tags / remove / close と読み取り失敗                                      |
| `MID` | `SqliteStore` (`MachineIdProvider` 実装)                                                               |
| `RPQ` | 置換キューの `replace`                                                                                 |
| `SQA` | `SqliteAccess` (`guard` / `transact` / `select` / `execute`)                                           |
| `SCH` | `openDatabase`                                                                                         |
| `DDP` | `defaultDbPath`                                                                                        |
| `MTK` | `mapToastKey`                                                                                          |
| `TAG` | `generateTag`                                                                                          |
| `TAL` | `allocateTag`                                                                                          |
| `SVA` | `SchedulingService.add` (新規登録)                                                                     |
| `SVL` | `SchedulingService.list`                                                                               |
| `SVP` | `SchedulingService` の保留の再開 (add / cancel / reRegisterAll)                                        |
| `SVX` | `SchedulingService.cancel`                                                                             |
| `AVL` | `evaluateAvailability` の結果                                                                          |
| `MNE` | `MockNotificationEnvironment` (`check` / `register` / `unregister` / `isRegistered`、Default との一致) |
| `NEV` | `DefaultNotificationEnvironment`                                                                       |
| `NSV` | `notificationSettingFromValue`                                                                         |
| `ERR` | `errors.dart` の例外型と `Hresult`                                                                     |
| `AVO` | `Availability`                                                                                         |
| `STO` | `ScheduledToast`                                                                                       |
| `W5C` | `w5Check` (レポート全体)                                                                               |
| `ARG` | `parseArgs` の受理                                                                                     |
| `CLI` | `run` の終了コード 0 と出力                                                                            |
| `CLE` | `run` の失敗と非 0                                                                                     |
| `FLL` | `formatListLine`                                                                                       |
| `MPR` | `MappingRecord`                                                                                        |
| `PRM` | `PendingRemoval`                                                                                       |
| `RRR` | `ReRegisterReport`                                                                                     |
| `WRG` | `WinRegistry` (実機テスト)                                                                             |
| `RAU` | `requireAumid`                                                                                         |
| `PUT` | `SqliteStore.put`                                                                                      |
| `PDR` | `pendingRemovals`                                                                                      |
| `CRM` | `completeRemoval`                                                                                      |
| `PCQ` | `purgeCompletedQueue`                                                                                  |
| `ABR` | `abortReplacement`                                                                                     |
| `SCD` | スキーマの制約と index                                                                                 |
| `SVR` | `SchedulingService.add` (置換)                                                                         |
| `W5A` | `w5Check` の AUMID 欄                                                                                  |
| `W5P` | `w5Check` の実行権限欄                                                                                 |
| `W5U` | `w5Check` の未明確な欄と照合しない欄                                                                   |
| `AVI` | `evaluateAvailability` の入力検証と下層アクセス                                                        |
| `ARE` | `parseArgs` の拒否                                                                                     |
| `CLD` | `run` の依存の呼び出し                                                                                 |
| `FAV` | `formatAvailability`                                                                                   |
| `FRR` | `formatReRegisterReport`                                                                               |
| `FWR` | `formatW5Report`                                                                                       |
