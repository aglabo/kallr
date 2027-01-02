# 未決事項: spec テストの見直しで見つかった点

状態: 未決 (2027-01-02 に、利用者が「未決事項として記述し、あとで決定して修正する」と決めた)

w1-w7-verify の spec テストの見直しで見つかった、仕様の判断が必要な点を記録する。
今は実装を直さず、現在の挙動を固定するテストも足していない。
決めたら、仕様の更新、失敗するテスト、実装の順で直す。

パスは `poc/windows/w1-w7-verify/lib/` からの相対パス。

## 一覧

| No. | 内容                                                  | 対象                             | 状態 |
| --- | ----------------------------------------------------- | -------------------------------- | ---- |
| 1   | AUMID の長さに上限がない                              | `environment/require_aumid.dart` | 解決 |
| 2   | 版が 1 の他アプリの DB と、空のパスを受け入れる       | `store/schema.dart`              | 解決 |
| 3   | `defaultDbPath` が空白だけの値を受け入れる            | `store/default_db_path.dart`     | 解決 |
| 4   | レジストリの値の型を確認しない                        | `windows/win_registry.dart`      | 未決 |
| 5   | 負の HRESULT の表示が崩れる                           | `errors.dart`                    | 未決 |
| 6   | 範囲外の日時と、`Z` 付きの `registered_at` を受理する | `store/sqlite_store.dart`        | 未決 |
| 7   | 保留中のキーを `remove` すると旧行が残る              | `store/sqlite_store.dart`        | 未決 |

## 1. AUMID の長さに上限がない

- 決定 (2027-01-02): 前後の空白を除いた値で 128 文字を上限にする。129 文字以上は `UsageException`。
- 根拠: Microsoft の Application User Model IDs は、128 文字以下で空白を含められないとしている。
- 反映: `requireAumid` と、environment の仕様 v1.4.0 (ENV-E-31)。

## 2. 版が 1 の他アプリの DB と、空のパスを受け入れる

- 決定 (2027-01-02): スキーマを作る SQL は空のファイルでだけ実行する。版 1 で 3 テーブルのどれかが無ければ `StorageException`。
  列と index の定義は調べない。空、または空白だけのパスも `StorageException`。
- 反映: `openDatabase`、db-migration.md 1.2.0、implementation-schedule.md 2.2.0。

## 3. `defaultDbPath` が空白だけの値を受け入れる

- 決定 (2027-01-02): 空白だけの `LOCALAPPDATA` は、未設定や空と同じく `StorageException`。
- 反映: `defaultDbPath`、implementation-schedule.md 2.3.0。

## 4. レジストリの値の型を確認しない

- 現状: `DisplayName` が文字列型でなくても (`REG_DWORD` など)、例外にならず、壊れた文字列を返す。
- 決めること: 型が違うときに `RegistryException` を投げるか。

## 5. 負の HRESULT の表示が崩れる

- 現状: `ScheduleException.toString` は、値が負 (符号付き 32 bit) だと `0x-7ff8ffa9` のように表示する。
  この場合は `Hresult` の定数 (正の値) とも一致しない。
- 補足: 実際の OS 呼び出しはまだ実装していないので、負の値が渡るかは未確認。
- 決めること: 符号なしの値にそろえるか。そろえる場所 (例外の生成側か、表示側か)。

## 6. 範囲外の日時と、`Z` 付きの `registered_at` を受理する

- 現状: 保存された日時が範囲外 (13 月など) だと、繰り上げて読む。
- 現状: 外部から書いた `Z` 付きの `registered_at` を受理し、UTC の値を返す。モデルの説明は「local」である。
- 決めること: 読み取りで拒否する (`StorageException`) か、今の挙動を仕様にするか。

## 7. 保留中のキーを `remove` すると旧行が残る

- 現状: 置換の保留中に `SqliteStore.remove` を呼ぶと、新しい行とキューの行は消え、旧行が残る。
  旧行の Tag は `tags()` に出るが、`pendingRemovals()` には出ないので、回収されない。
- 補足: `SchedulingService` は、先に保留を処理してから削除する (SCH-R-036)。通常の経路では起きないと見込まれる。
- 決めること: 呼び出し側の責任として仕様に書くか、`remove` で旧行も消すか。

## 決定済みで対応しないもの

- 2 プロセスが同時に初回の `machineId()` を呼ぶと、片方が `StorageException` になる。
  CLI の同時実行は仕様の対象外と決まっているので、対応しない
  (specifications-index.md、SCH-E-24)。

## 関連する残作業

- IDX-DD-09: `mapToastKey` とそのテスト (`T-WDV-MTK-*`) は、削除すると決まっているが、まだ残っている。
- `machine-id-save-transaction-note.md` の `T-WDV-MID-05` と `T-WDV-MID-16` は、
  テストの見直しの開始時点で該当するテストがなかった。参照の見直しが必要。
