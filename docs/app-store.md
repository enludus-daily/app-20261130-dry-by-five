# App Store 提出の準備

> 名前・説明・キーワードなどの正本は `docs/app-store.json`（`.github/workflows/asc.yml` の metadata が App Store Connect に API で入れる）。ここは審査の危険と、本人がすることの記録。

| 項目 | 内容 |
|---|---|
| Bundle ID | com.enludus.daily.023 |
| アプリ名 | ほしもの日和：洗濯物を守れ / Dry by Five: Laundry Defense |
| サポート URL | https://github.com/enludus-daily/app-20261130-dry-by-five/issues |
| プライバシーポリシー URL | https://github.com/enludus-daily/app-20261130-dry-by-five/blob/main/PRIVACY.md |
| 年齢区分の答え | すべて「なし」の想定（暴力・ギャンブル・Web 閲覧・生成 AI・ユーザー間のやりとりなし）→ 4+。本人が入力 |
| 輸出コンプライアンス | `ITSAppUsesNonExemptEncryption = NO`（標準の暗号だけ。ビルドの答えは asc が NO で入れる） |

## 審査の危険

- 4.3(b) の種類に当たらない理由：懐中電灯・効果音・壁紙・単純なタイマー・占い・出会いのどれでもない。決まり（天気・乾き・道具・敵）を持つゲーム
- 既存のアプリとの意味のある違い：洗濯物を天気から守り、日なた（早く乾く）と傘の日陰（雨は防ぐが遅い）を取り引きするタワーディフェンス。iOS で同じ遊びは見当たらない（Rain Storm LCD は雨をよけるだけ、Laundry Rush は経営）
- 長く使える価値（4.2）：日付で変わる毎日の天気、ベランダ 20（Pro 50）、続けた日数と星
- 他社の名前・商標・見た目を使っていないか：使っていない。絵はすべて Canvas で自作、音は端末で合成
- Apple Intelligence を使う場合、使えない端末での動き：使わない

## 収益の道筋（本人が選ぶ）

- 買い切りの Pro ¥480（StoreKit 2、`com.enludus.daily.023.pro`）。広告なし
- 理由：README の「課金」と勝算の表

## App プライバシーの答え（下書き。申告は本人。公開 API がない）

- データの収集：**なし**（根拠：通信しない、解析・広告 SDK なし、保存は端末の UserDefaults だけ）
- トラッキング：なし
- Privacy manifest：`App/Resources/PrivacyInfo.xcprivacy`（UserDefaults: CA92.1）

## スクリーンショット

CI の artifact `screenshots`（iPhone Duo のシミュレータ）。足りない画面は本人と相談。

## 本人がすること

- [ ] App プライバシーを申告する（API がない）
- [ ] 年齢区分を答える
- [ ] TestFlight で動作を確かめる（内部テストのグループ `daily-internal` に自動で配信される）
- [ ] スクリーンショットを確かめる
- [ ] 審査に提出する
